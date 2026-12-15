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
  ProductRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _productsRef(
    String businessId,
  ) {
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

    try {
      final DocumentReference<Map<String, dynamic>> productRef =
          _productsRef(businessId).doc();

      await productRef.set(
        product.toCreateMap(
          uid: createdBy,
          serverTimestamp: FieldValue.serverTimestamp(),
        ),
      );

      return productRef.id;
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'ProductRepository.createProduct',
      );

      throw mapError(
        error,
        fallbackMessage: 'Unable to save product.',
      );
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
      final DocumentReference<Map<String, dynamic>> productRef =
          _productsRef(businessId).doc(product.id);

      // Never create a document via the edit path: if the product is not
      // in *this* business, fail instead of writing across tenants.
      final DocumentSnapshot<Map<String, dynamic>> existing =
          await productRef.get();
      if (!existing.exists) {
        throw const NotFoundException();
      }

      await productRef.update(
        product.toUpdateMap(
          uid: updatedBy,
          serverTimestamp: FieldValue.serverTimestamp(),
        ),
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'ProductRepository.updateProduct',
      );

      throw mapError(
        error,
        fallbackMessage: 'Unable to update product.',
      );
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
      final DocumentReference<Map<String, dynamic>> productRef =
          _productsRef(businessId).doc(productId);

      final DocumentSnapshot<Map<String, dynamic>> existing =
          await productRef.get();
      if (!existing.exists) {
        throw const NotFoundException();
      }

      final Product current = Product.fromDocument(existing);
      if (!current.isActive) return; // Already deleted/inactive.

      await productRef.update(<String, dynamic>{
        'isActive': false,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': updatedBy,
      });
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'ProductRepository.deleteProduct',
      );

      throw mapError(
        error,
        fallbackMessage: 'Unable to delete product.',
      );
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

  /// Fetches a page of products for the given filter.
  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = ProductQueryLimits.pageSize,
  }) async {
    try {
      if (filter.hasQuery) {
        return await _fetchSearchResults(
          businessId: businessId,
          filter: filter,
        );
      }

      return await _fetchFilteredPage(
        businessId: businessId,
        filter: filter,
        cursor: cursor,
        limit: limit,
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'ProductRepository.fetchProducts',
      );

      throw mapError(
        error,
        fallbackMessage: ErrorMessages.loadProducts,
      );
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

    await _productsRef(businessId).doc(productId).update(<String, dynamic>{
      'isActive': !product.isActive,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': updatedBy,
    });
  }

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

          throw mapError(
            error,
            fallbackMessage: ErrorMessages.loadProduct,
          );
        });
  }

  /// Reads a single product once.
  Future<Product?> getProduct({
    required String businessId,
    required String productId,
  }) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await _productsRef(businessId).doc(productId).get();

      if (!doc.exists) return null;

      return Product.fromDocument(doc);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'ProductRepository.getProduct',
      );

      throw mapError(
        error,
        fallbackMessage: ErrorMessages.loadProduct,
      );
    }
  }

  /// Server-filtered, server-sorted, cursor-paged read.
  Future<ProductQueryResult> _fetchFilteredPage({
    required String businessId,
    required ProductFilter filter,
    required Object? cursor,
    required int limit,
  }) async {
    Query<Map<String, dynamic>> query = _buildBaseQuery(
      businessId,
      filter,
    );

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

    final QuerySnapshot<Map<String, dynamic>> snapshot =
        await query.limit(limit + 1).get();

    final List<Product> fetched = snapshot.docs
        .map(Product.fromDocument)
        .toList(growable: false);

    final bool hasMore = fetched.length > limit;

    final List<Product> page = hasMore
        ? fetched.sublist(0, limit)
        : fetched;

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
        merged.putIfAbsent(
          doc.id,
          () => Product.fromDocument(doc),
        );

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
  static void _sortInMemory(
    List<Product> products,
    ProductSortOrder sort,
  ) {
    final DateTime epoch = DateTime.fromMillisecondsSinceEpoch(0);

    int compare(Product a, Product b) {
      final int primary = switch (sort) {
        ProductSortOrder.nameAscending =>
          a.nameLower.compareTo(b.nameLower),

        ProductSortOrder.sellingPriceAscending =>
          a.sellingPrice.compareTo(b.sellingPrice),

        ProductSortOrder.sellingPriceDescending =>
          b.sellingPrice.compareTo(a.sellingPrice),

        ProductSortOrder.stockAscending =>
          a.stockQuantity.compareTo(b.stockQuantity),

        ProductSortOrder.recentlyUpdated =>
          (b.updatedAt ?? epoch).compareTo(a.updatedAt ?? epoch),
      };

      if (primary != 0) return primary;

      return a.nameLower.compareTo(b.nameLower);
    }

    products.sort(compare);
  }
}