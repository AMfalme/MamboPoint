import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/product.dart';
import '../domain/product_filter.dart';
import 'product_reader.dart';
import 'product_writer.dart';

/// Query sizing for the product list.
class ProductQueryLimits {
  const ProductQueryLimits._();

  static const int pageSize = 50;
  static const int searchPerFieldLimit = 60;
  static const int searchCombinedLimit = 200;
}

/// Firestore-backed product repository.
///
/// Handles both reading and writing products.
class ProductRepository implements ProductReader, ProductWriter {
  ProductRepository(
    this._firestore, {
    Future<void> Function(String publicId)? imageDeleter,
  }) : _imageDeleter = imageDeleter;

  final FirebaseFirestore _firestore;

  /// Best-effort Cloudinary asset deletion (trusted backend callback).
  /// Null in the default provider wiring: cleanup becomes a no-op.
  final Future<void> Function(String publicId)? _imageDeleter;

  CollectionReference<Map<String, dynamic>> _productsRef(String businessId) {
    return _firestore.collection(FirestorePaths.products(businessId));
  }

  /// Creates a product in the business-scoped collection.
  ///
  /// Firestore generates the document ID. Audit timestamps are generated
  /// by the Firestore server.
  @override
  Future<String> createProduct({
    required String businessId,
    required Product product,
    required String createdBy,
  }) async {
    _requireBusinessId(businessId);
    if (createdBy.trim().isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }

    // DIAGNOSTIC (createProduct): the current step is captured so a
    // permission-denied can be attributed to the exact Firestore
    // operation (business read vs product set) — the app otherwise only
    // ever sees "permission-denied". Declared before try so the catch
    // block can read it. Safe in release: operation names + Firebase
    // codes only, no document contents or credentials.
    String step = 'step0:prepare';
    try {
      final DocumentReference<Map<String, dynamic>> productRef = _productsRef(
        businessId,
      ).doc();

      // Ownership is derived from the business document (ownerId), never
      // from the payload: staff create products *for* the business.
      step = 'step1:read-business-owner';
      final String ownerId = await _requireBusinessOwnerId(businessId);

      step = 'step2:set-product';
      await productRef.set(
        product.toCreateMap(
          uid: createdBy.trim(),
          documentId: productRef.id,
          businessId: businessId,
          ownerId: ownerId,
          serverTimestamp: FieldValue.serverTimestamp(),
        ),
      );

      return productRef.id;
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'ProductRepository.createProduct '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
      );

      final AppException mapped = mapError(
        error,
        fallbackMessage: 'Unable to save product.',
      );
      // Keep the original Firebase code/message distinguishable from the
      // user-friendly copy (mapError already copies both; this repeats
      // the code explicitly in case the mapper changes).
      if (firebaseCode != null &&
          mapped.code != firebaseCode &&
          mapped.technicalMessage == null) {
        throw AppException(
          userMessage: mapped.userMessage,
          technicalMessage: error.toString(),
          code: firebaseCode,
        );
      }
      throw mapped;
    }
  }

  /// Updates an existing product in the business-scoped collection.
  ///
  /// Guards against cross-tenant mistakes at the repository level (the
  /// rules remain the authority): an empty business id, an empty product
  /// id, or a product that does not exist *in this business* is an error,
  /// never a silent create in the wrong tenant.
  @override
  Future<void> updateProduct({
    required String businessId,
    required Product product,
    required String updatedBy,
  }) async {
    _requireBusinessId(businessId);
    if (product.id.trim().isEmpty) {
      throw const AppException(
        userMessage: 'We could not identify the product to update.',
        code: 'missing-product-id',
      );
    }
    if (updatedBy.trim().isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }

    try {
      final DocumentReference<Map<String, dynamic>> productRef = _productsRef(
        businessId,
      ).doc(product.id);

      // Never create a document via the edit path: if the product is not
      // in *this* business, fail instead of writing across tenants.
      final DocumentSnapshot<Map<String, dynamic>> existing = await productRef
          .get();
      if (!existing.exists) {
        throw const NotFoundException();
      }

      // Ownership is frozen: stamp the stored values back (and let the
      // rules reject any rewrite). Legacy documents without the fields
      // are migrated to the business-derived owner on first edit.
      final Product stored = Product.fromDocument(existing);
      final String ownerId = stored.ownerId.isNotEmpty
          ? stored.ownerId
          : await _requireBusinessOwnerId(businessId);

      final Map<String, dynamic> payload = product.toUpdateMap(
        uid: updatedBy,
        businessId: businessId,
        ownerId: ownerId,
        serverTimestamp: FieldValue.serverTimestamp(),
      );

      // Full-document update (set without merge) so every field —
      // including legacy-missing businessId/ownerId/isPublic — is
      // presented to isValidProduct() for validation.
      await productRef.set(payload);

      // Best-effort Cloudinary cleanup when the image was replaced or
      // removed. Never fails the edit: asset deletion needs the trusted
      // backend and is safely skipped when unconfigured.
      await _deleteReplacedCloudinaryImage(
        previousPublicId: stored.imagePublicId,
        nextPublicId: payload['imagePublicId'] as String?,
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'ProductRepository.updateProduct');

      throw mapError(error, fallbackMessage: 'Unable to update product.');
    }
  }

  /// Soft-deletes a product: sets `isActive` to false (rules deny hard
  /// deletes). Deleting an already-inactive or missing product is a
  /// no-op-friendly error only when the document truly is absent.
  @override
  Future<void> deleteProduct({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {
    _requireBusinessId(businessId);
    if (productId.trim().isEmpty) {
      throw const AppException(
        userMessage: 'We could not identify the product to delete.',
        code: 'missing-product-id',
      );
    }
    if (updatedBy.trim().isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }

    try {
      final DocumentReference<Map<String, dynamic>> productRef = _productsRef(
        businessId,
      ).doc(productId);

      final DocumentSnapshot<Map<String, dynamic>> existing = await productRef
          .get();
      if (!existing.exists) {
        throw const NotFoundException();
      }

      final Product current = Product.fromDocument(existing);
      if (!current.isActive) return; // Already deleted/inactive.

      // Full-document write (not a partial update) so the rules validate
      // the complete shape, including legacy-missing ownership fields.
      final String ownerId = current.ownerId.isNotEmpty
          ? current.ownerId
          : await _requireBusinessOwnerId(businessId);

      await productRef.set(
        current
            .copyWith(businessId: businessId, ownerId: ownerId, isActive: false)
            .toUpdateMap(
              uid: updatedBy,
              businessId: businessId,
              ownerId: ownerId,
              serverTimestamp: FieldValue.serverTimestamp(),
            ),
      );

      // Best-effort Cloudinary cleanup (see updateProduct).
      await _deleteReplacedCloudinaryImage(
        previousPublicId: current.imagePublicId,
        nextPublicId: current.imagePublicId,
        forceDelete: true,
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'ProductRepository.deleteProduct');

      throw mapError(error, fallbackMessage: 'Unable to delete product.');
    }
  }

  void _requireBusinessId(String businessId) {
    if (businessId.trim().isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }
  }

  /// Reads the business document and returns its `ownerId`.
  ///
  /// Product ownership is derived here (and re-derived by the rules from
  /// the same document), never taken from client payloads.
  Future<String> _requireBusinessOwnerId(String businessId) async {
    final DocumentSnapshot<Map<String, dynamic>> businessDoc = await _firestore
        .collection(FirestorePaths.businessesCollection)
        .doc(businessId)
        .get();
    if (!businessDoc.exists) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
        technicalMessage: 'Business document missing for product write',
      );
    }
    final String ownerId = (businessDoc.data()?['ownerId'] as String? ?? '')
        .trim();
    if (ownerId.isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
        technicalMessage: 'Business ownerId missing for product write',
      );
    }
    return ownerId;
  }

  /// Best-effort deletion of a replaced/removed Cloudinary asset.
  ///
  /// Goes through the trusted-backend callback in [CloudinaryService]:
  /// when no deletion backend is configured it throws
  /// `deletion-not-configured` *before* any network call, which we treat
  /// as a successful no-op. Firestore metadata is already authoritative
  /// by the time this runs, so failures never fail the product write.
  /// [forceDelete] deletes even when the public id is unchanged (the
  /// soft-delete path, where the product leaves sale but keeps its
  /// image reference for potential reactivation — see call site).
  Future<void> _deleteReplacedCloudinaryImage({
    required String? previousPublicId,
    required String? nextPublicId,
    bool forceDelete = false,
  }) async {
    final String previous = (previousPublicId ?? '').trim();
    if (previous.isEmpty) return;
    if (!forceDelete && previous == (nextPublicId ?? '').trim()) return;

    try {
      await _imageDeleter?.call(previous);
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'ProductRepository.deleteReplacedCloudinaryImage',
        data: <String, Object?>{'publicId': previous},
      );
    }
  }

  /// Fetches a page of products for the given filter.
  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = ProductQueryLimits.pageSize,
  }) async {
    // DIAGNOSTIC (fetchProducts): label the failing sub-operation so a
    // permission-denied / failed-precondition (missing composite index)
    // can be attributed without guessing. The catch log carries the
    // Firebase code (e.g. `failed-precondition` for a missing index,
    // with the index-creation URL in the message).
    String step = 'step0:prepare';
    try {
      if (filter.hasQuery) {
        step = 'step1:search';
        return await _fetchSearchResults(
          businessId: businessId,
          filter: filter,
        );
      }

      step = 'step1:filtered-page';
      return await _fetchFilteredPage(
        businessId: businessId,
        filter: filter,
        cursor: cursor,
        limit: limit,
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'ProductRepository.fetchProducts '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'query': filter.query,
          'status': filter.status.name,
          'sort': filter.sort.name,
        },
      );

      final AppException mapped = mapError(
        error,
        fallbackMessage: ErrorMessages.loadProducts,
      );
      if (firebaseCode != null &&
          mapped.code != firebaseCode &&
          mapped.technicalMessage == null) {
        throw AppException(
          userMessage: mapped.userMessage,
          technicalMessage: error.toString(),
          code: firebaseCode,
        );
      }
      throw mapped;
    }
  }

  /// Toggles a product's active status.
  @override
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {
    _requireBusinessId(businessId);
    if (updatedBy.trim().isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }

    final product = await getProduct(
      businessId: businessId,
      productId: productId,
    );

    if (product == null) throw const NotFoundException();

    final String ownerId = product.ownerId.isNotEmpty
        ? product.ownerId
        : await _requireBusinessOwnerId(businessId);

    await _productsRef(businessId)
        .doc(productId)
        .set(
          product
              .copyWith(
                businessId: businessId,
                ownerId: ownerId,
                isActive: !product.isActive,
              )
              .toUpdateMap(
                uid: updatedBy,
                businessId: businessId,
                ownerId: ownerId,
                serverTimestamp: FieldValue.serverTimestamp(),
              ),
        );
  }

  /// Public Shop catalogue across all businesses.
  ///
  /// Collection-group query constrained server-side to
  /// `isActive == true && isPublic == true` (the public read rule), with
  /// an optional single-category equality filter. Results are ordered by
  /// name in memory; the collection-group index on
  /// `(isActive, isPublic, categoryId)` serves the filter.
  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = ProductQueryLimits.searchCombinedLimit,
  }) async {
    String step = 'step0:build-query';
    try {
      Query<Map<String, dynamic>> query = _firestore
          .collectionGroup(FirestorePaths.productsCollection)
          .where('isActive', isEqualTo: true)
          .where('isPublic', isEqualTo: true);

      if (categoryId != null && categoryId.isNotEmpty) {
        query = query.where('categoryId', isEqualTo: categoryId);
      }

      step = 'step1:collection-group-get';
      final QuerySnapshot<Map<String, dynamic>> snapshot = await query
          .limit(limit)
          .get();

      step = 'step2:parse-and-redact';
      final List<Product> products = snapshot.docs
          .map(Product.fromDocument)
          .where((Product p) => p.isPubliclyVisible)
          .map(redactForPublicShop)
          .toList(growable: false);

      products.sort(
        (Product a, Product b) => a.nameLower.compareTo(b.nameLower),
      );
      return List<Product>.unmodifiable(products);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'ProductRepository.fetchPublicProducts '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'categoryId': categoryId,
          'limit': limit,
          'hasCategoryFilter': categoryId != null && categoryId.isNotEmpty,
        },
      );
      final AppException mapped = mapError(
        error,
        fallbackMessage: ErrorMessages.loadProducts,
      );
      if (firebaseCode != null &&
          mapped.code != firebaseCode &&
          mapped.technicalMessage == null) {
        throw AppException(
          userMessage: mapped.userMessage,
          technicalMessage: error.toString(),
          code: firebaseCode,
        );
      }
      throw mapped;
    }
  }

  /// Storefront-safe projection of a publicly-visible product.
  ///
  /// Collection-group reads return whole documents (rules cannot strip
  /// fields), so the client drops business-private data before it can
  /// reach shop widgets/cart storage: cost price, low-stock threshold,
  /// owner uid, audit stamps, internal Cloudinary ids/metadata and
  /// search tokens. Selling price, name, SKU, unit, category snapshot,
  /// description, the public image delivery URL and the on-hand count
  /// (which the storefront displays and caps the guest cart by) remain.
  ///
  /// NOTE: this is defence-in-depth for the app layer only. The raw
  /// Firestore response still contains the dropped fields to anyone who
  /// queries the API directly; a leak-free storefront needs a separate
  /// public projection collection (see `docs/FIRESTORE_DATA_MODEL.md`).
  static Product redactForPublicShop(Product product) => Product(
    id: product.id,
    businessId: product.businessId,
    ownerId: '',
    name: product.name,
    sku: product.sku,
    categoryId: product.categoryId,
    categoryName: product.categoryName,
    description: product.description,
    unit: product.unit,
    purchasePrice: 0,
    sellingPrice: product.sellingPrice,
    stockQuantity: product.stockQuantity,
    lowStockThreshold: 0,
    imageUrl: product.imageUrl,
    // Internal Cloudinary ids / metadata are dropped; the delivery
    // URL above is all the storefront needs.
    imagePublicId: null,
    imageFormat: null,
    imageWidth: null,
    imageHeight: null,
    imageResourceType: null,
    isActive: product.isActive,
    isPublic: product.isPublic,
    createdAt: null,
    updatedAt: null,
    createdBy: null,
    updatedBy: null,
    nameTokens: const <String>[],
  );

  /// Watches a single product.
  Stream<Product?> watchProduct({
    required String businessId,
    required String productId,
  }) {
    return _productsRef(businessId)
        .doc(productId)
        .snapshots()
        .map((DocumentSnapshot<Map<String, dynamic>> doc) {
          if (!doc.exists) return null;
          return Product.fromDocument(doc);
        })
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'ProductRepository.watchProduct',
          );

          throw mapError(error, fallbackMessage: ErrorMessages.loadProduct);
        });
  }

  /// Reads a single product once.
  Future<Product?> getProduct({
    required String businessId,
    required String productId,
  }) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _productsRef(
        businessId,
      ).doc(productId).get();

      if (!doc.exists) return null;

      return Product.fromDocument(doc);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'ProductRepository.getProduct');

      throw mapError(error, fallbackMessage: ErrorMessages.loadProduct);
    }
  }

  /// Server-filtered, server-sorted, cursor-paged read.
  Future<ProductQueryResult> _fetchFilteredPage({
    required String businessId,
    required ProductFilter filter,
    required Object? cursor,
    required int limit,
  }) async {
    Query<Map<String, dynamic>> query = _buildBaseQuery(businessId, filter);

    query = query.orderBy(
      filter.sort.firestoreField,
      descending: filter.sort.descending,
    );

    final ProductSortOrder? tieBreaker = filter.sort.tieBreaker;

    if (tieBreaker != null) {
      query = query.orderBy(
        tieBreaker.firestoreField,
        descending: tieBreaker.descending,
      );
    }

    if (cursor is DocumentSnapshot<Map<String, dynamic>>) {
      query = query.startAfterDocument(cursor);
    }

    final QuerySnapshot<Map<String, dynamic>> snapshot = await query
        .limit(limit + 1)
        .get();

    final List<Product> fetched = snapshot.docs
        .map(Product.fromDocument)
        .toList(growable: false);

    final bool hasMore = fetched.length > limit;

    final List<Product> page = hasMore ? fetched.sublist(0, limit) : fetched;

    final List<Product> visible = page
        .where(filter.matches)
        .toList(growable: false);

    final DocumentSnapshot<Map<String, dynamic>>? lastDocument =
        snapshot.docs.isEmpty
        ? null
        : snapshot.docs[page.isEmpty ? 0 : page.length - 1];

    return ProductQueryResult(
      products: visible,
      hasMore: hasMore,
      cursor: lastDocument,
    );
  }

  /// Applies filters Firestore can express directly.
  Query<Map<String, dynamic>> _buildBaseQuery(
    String businessId,
    ProductFilter filter,
  ) {
    Query<Map<String, dynamic>> query = _productsRef(businessId);

    final bool? isActive = filter.status.isActiveValue;

    if (isActive != null) {
      query = query.where('isActive', isEqualTo: isActive);
    }

    final String? categoryId = filter.categoryId;

    if (categoryId != null) {
      query = query.where('categoryId', isEqualTo: categoryId);
    }

    return query;
  }

  /// Free-text search across name, SKU and barcode.
  Future<ProductQueryResult> _fetchSearchResults({
    required String businessId,
    required ProductFilter filter,
  }) async {
    const String maxSuffix = '\uf8ff';

    final String needle = filter.normalizedQuery;

    final Query<Map<String, dynamic>> base = _buildBaseQuery(
      businessId,
      filter,
    );

    final List<Future<QuerySnapshot<Map<String, dynamic>>>> pending =
        <Future<QuerySnapshot<Map<String, dynamic>>>>[
          base
              .where('nameTokens', arrayContains: needle)
              .limit(ProductQueryLimits.searchPerFieldLimit)
              .get(),

          base
              .where('nameLower', isGreaterThanOrEqualTo: needle)
              .where('nameLower', isLessThanOrEqualTo: '$needle$maxSuffix')
              .limit(ProductQueryLimits.searchPerFieldLimit)
              .get(),

          base
              .where('skuLower', isGreaterThanOrEqualTo: needle)
              .where('skuLower', isLessThanOrEqualTo: '$needle$maxSuffix')
              .limit(ProductQueryLimits.searchPerFieldLimit)
              .get(),
        ];

    if (_looksLikeBarcode(needle)) {
      pending.add(
        base
            .where('barcode', isGreaterThanOrEqualTo: needle)
            .where('barcode', isLessThanOrEqualTo: '$needle$maxSuffix')
            .limit(ProductQueryLimits.searchPerFieldLimit)
            .get(),
      );
    }

    final List<QuerySnapshot<Map<String, dynamic>>> snapshots =
        await Future.wait(pending);

    final Map<String, Product> merged = <String, Product>{};

    for (final QuerySnapshot<Map<String, dynamic>> snapshot in snapshots) {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs) {
        merged.putIfAbsent(doc.id, () => Product.fromDocument(doc));

        if (merged.length >= ProductQueryLimits.searchCombinedLimit) {
          break;
        }
      }

      if (merged.length >= ProductQueryLimits.searchCombinedLimit) {
        break;
      }
    }

    final List<Product> refined = merged.values
        .where(filter.matches)
        .toList(growable: true);

    _sortInMemory(refined, filter.sort);

    return ProductQueryResult(
      products: List<Product>.unmodifiable(refined),
      hasMore: false,
    );
  }

  static bool _looksLikeBarcode(String needle) {
    return needle.isNotEmpty && RegExp(r'^[0-9]+$').hasMatch(needle);
  }

  /// Orders merged search results in memory.
  static void _sortInMemory(List<Product> products, ProductSortOrder sort) {
    final DateTime epoch = DateTime.fromMillisecondsSinceEpoch(0);

    int compare(Product a, Product b) {
      final int primary = switch (sort) {
        ProductSortOrder.nameAscending => a.nameLower.compareTo(b.nameLower),

        ProductSortOrder.sellingPriceAscending => a.sellingPrice.compareTo(
          b.sellingPrice,
        ),

        ProductSortOrder.sellingPriceDescending => b.sellingPrice.compareTo(
          a.sellingPrice,
        ),

        ProductSortOrder.stockAscending => a.stockQuantity.compareTo(
          b.stockQuantity,
        ),

        ProductSortOrder.recentlyUpdated => (b.updatedAt ?? epoch).compareTo(
          a.updatedAt ?? epoch,
        ),
      };

      if (primary != 0) return primary;

      return a.nameLower.compareTo(b.nameLower);
    }

    products.sort(compare);
  }
}
