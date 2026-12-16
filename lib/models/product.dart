import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/product_limits.dart';
import '../core/constants/units.dart';
import '../core/utils/firestore_converters.dart';
import '../core/utils/search_tokens.dart';

/// Derived stock state used by the product list, details page and the stock
/// filter (spec section 8).
///
/// This is deliberately computed rather than stored so it can never drift
/// away from `stockQuantity` / `lowStockThreshold`.
enum StockStatus {
  inStock('In Stock'),
  lowStock('Low Stock'),
  outOfStock('Out of Stock');

  const StockStatus(this.label);

  /// Human readable label, also used to keep status communicable without
  /// relying on colour alone (spec section 31).
  final String label;
}

/// A product sold by a business.
///
/// Document: `businesses/{businessId}/products/{productId}`
///
/// Field set and semantics follow spec section 4. Nullable fields
/// (`barcode`, `categoryId`, `categoryName`, `description`, `imageUrl`) are
/// written explicitly as `null` rather than omitted, so the document shape is
/// stable and the security rules can validate every field.
class Product {
  /// Redirecting constructor: canonicalises the fields the security
  /// rules validate strictly (name, sku, barcode, categoryId,
  /// categoryName, description, unit must be trimmed and non-empty
  /// when present; imageWidth/imageHeight must be ints or null).
  ///
  /// nameLower/skuLower are derived from the canonical values with a
  /// plain toLowerCase(), which is exactly what firestore.rules
  /// (isValidProduct) compares against, so any constructed product -
  /// form, seed, test, or fromMap - yields a rules-valid payload
  /// shape. Note the constructor is no longer const: buildNameTokens
  /// runs whenever nameTokens is not supplied explicitly.
  Product({
    required this.id,
    required String name,
    required String sku,
    this.businessId = '',
    this.ownerId = '',
    String? barcode,
    String? categoryId,
    String? categoryName,
    String? description,
    String? unit,
    this.purchasePrice = 0,
    this.sellingPrice = 0,
    this.stockQuantity = 0,
    this.lowStockThreshold = 0,
    this.imageUrl,
    this.imagePublicId,
    this.imageFormat,
    int? imageWidth,
    int? imageHeight,
    this.imageResourceType,
    this.isActive = true,
    this.isPublic = false,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.updatedBy,
    List<String>? nameTokens,
  }) : name = name.trim(),
       sku = sku.trim(),
       barcode = trimmedOrNull(barcode),
       categoryId = trimmedOrNull(categoryId),
       categoryName = trimmedOrNull(categoryName),
       description = trimmedOrNull(description),
       unit = ProductUnits.orDefault(unit),
       imageWidth = imageWidth?.round(),
       imageHeight = imageHeight?.round(),
       nameTokens = nameTokens ?? buildNameTokens(name);

  final String id;

  /// Owning business. Mirrors the `businesses/{businessId}` path segment;
  /// the security rules require it to equal the path on every write, so a
  /// document can never be spoofed into another tenant. Empty on legacy
  /// documents written before this field existed.
  final String businessId;

  /// UID of the business owner (the business document's `ownerId`).
  ///
  /// Deliberately *not* the acting user: staff edits keep the original
  /// business owner here. The rules derive the expected value from the
  /// business document and freeze it on update.
  final String ownerId;

  /// Display name, required (spec section 5.1).
  final String name;

  /// Stock Keeping Unit, unique within the business (spec section 5.2).
  final String sku;

  /// Optional barcode, unique within the business when present
  /// (spec section 5.3).
  final String? barcode;

  /// Primary relationship to `businesses/{businessId}/categories/{id}`.
  final String? categoryId;

  /// Snapshot of the category name for list performance (spec section 4).
  /// Kept in sync by the category rename path.
  final String? categoryName;

  final String? description;

  /// Unit of measurement, see [ProductUnits] (spec section 6).
  final String unit;

  /// What the business pays to acquire the product.
  final double purchasePrice;

  /// What the customer pays.
  final double sellingPrice;

  /// Quantity on hand. Integer to avoid floating point drift.
  final int stockQuantity;

  /// At or below this quantity the product reports [StockStatus.lowStock].
  final int lowStockThreshold;

  /// Secure delivery URL of the image (Cloudinary), if any.
  final String? imageUrl;

  /// Cloudinary public id of the image, e.g.
  /// `mambopoint/products/biz-1/abcd1234`. Used to build transformed delivery
  /// URLs and to delete the asset via the trusted backend.
  final String? imagePublicId;

  /// Image format returned by Cloudinary (jpg, png, webp, svg ...).
  final String? imageFormat;

  /// Image width in pixels.
  final int? imageWidth;

  /// Image height in pixels.
  final int? imageHeight;

  /// Resource type returned by Cloudinary (`image`).
  final String? imageResourceType;

  /// Inactive products stay in Firestore but leave the POS selection
  /// (spec section 9).
  final bool isActive;

  /// Whether an active product may appear in the public Shop catalogue
  /// (collection-group read). Defaults to false: creating a product
  /// never publishes it implicitly. Legacy documents without the field
  /// read as non-public.
  final bool isPublic;

  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;
  final String? updatedBy;

  /// Lowercase word prefixes persisted for `array-contains` search.
  /// See [buildNameTokens].
  final List<String> nameTokens;

  /// Lowercase name, persisted for sorting and case-insensitive matching.
  /// Must equal name.toLowerCase() exactly (see firestore.rules).
  String get nameLower => normalizeName(name);

  /// Lowercase SKU for prefix search. Must equal sku.toLowerCase()
  /// exactly, internal whitespace included (see firestore.rules).
  String get skuLower => normalizeSku(sku);

  /// Stock state derived from [stockQuantity] and [lowStockThreshold].
  StockStatus get stockStatus {
    if (stockQuantity <= 0) return StockStatus.outOfStock;
    if (lowStockThreshold > 0 && stockQuantity <= lowStockThreshold) {
      return StockStatus.lowStock;
    }
    return StockStatus.inStock;
  }

  /// Selling price minus purchase price (spec section 19).
  double get estimatedMargin => sellingPrice - purchasePrice;

  /// Gross margin as a percentage of the selling price, or `null` when no
  /// selling price has been set. This is an estimate only: it excludes
  /// overheads, discounts, taxes and wastage.
  double? get marginPercentage {
    if (sellingPrice <= 0) return null;
    return (estimatedMargin / sellingPrice) * 100;
  }

  /// True when the product is priced below cost. The UI warns rather than
  /// blocks, because loss leaders and clearance are legitimate
  /// (spec section 7).
  bool get isBelowCost => sellingPrice < purchasePrice;

  /// Whether an active product may be shown in the public Shop.
  bool get isPubliclyVisible => isActive && isPublic;

  bool get hasImage => (imageUrl ?? '').trim().isNotEmpty;

  /// Whether the product has a Cloudinary-managed image with a public id.
  bool get hasCloudinaryImage => (imagePublicId ?? '').trim().isNotEmpty;

  bool get hasBarcode => (barcode ?? '').trim().isNotEmpty;

  /// Name of the category to display, falling back to a neutral label.
  String get categoryLabel => (categoryName ?? '').trim().isEmpty
      ? 'Uncategorised'
      : categoryName!.trim();

  /// Case-insensitive match across name, SKU and barcode.
  ///
  /// Used to refine Firestore prefix queries and to filter an already-loaded
  /// page without another round trip (spec section 11).
  bool matchesQuery(String query) {
    final String needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    if (name.toLowerCase().contains(needle)) return true;
    // skuLower preserves internal whitespace (rules require
    // skuLower == sku.lower()), so also match whitespace-stripped forms.
    if (skuLower.contains(needle)) return true;
    final String needleNoSpaces = needle.replaceAll(RegExp(r'\s+'), '');
    if (needleNoSpaces.isNotEmpty &&
        skuLower.replaceAll(RegExp(r'\s+'), '').contains(needleNoSpaces)) {
      return true;
    }
    return (barcode ?? '').toLowerCase().contains(needle);
  }

  factory Product.fromMap(String id, Map<String, dynamic> map) => Product(
    id: trimmedOrNull(map['id']) ?? id,
    businessId: stringOrEmpty(map['businessId']),
    ownerId: stringOrEmpty(map['ownerId']),
    name: stringOrEmpty(map['name']),
    sku: stringOrEmpty(map['sku']),
    barcode: trimmedOrNull(map['barcode']),
    categoryId: trimmedOrNull(map['categoryId']),
    categoryName: trimmedOrNull(map['categoryName']),
    description: trimmedOrNull(map['description']),
    unit: ProductUnits.orDefault(trimmedOrNull(map['unit'])),
    purchasePrice: doubleFrom(map['purchasePrice']),
    sellingPrice: doubleFrom(map['sellingPrice']),
    stockQuantity: intFrom(map['stockQuantity']),
    lowStockThreshold: intFrom(map['lowStockThreshold']),
    imageUrl: trimmedOrNull(map['imageUrl']),
    imagePublicId: trimmedOrNull(map['imagePublicId']),
    imageFormat: trimmedOrNull(map['imageFormat']),
    imageWidth: map['imageWidth'] is int ? map['imageWidth'] as int : null,
    imageHeight: map['imageHeight'] is int ? map['imageHeight'] as int : null,
    imageResourceType: trimmedOrNull(map['imageResourceType']),
    isActive: boolFrom(map['isActive'], fallback: true),
    isPublic: boolFrom(map['isPublic'], fallback: false),
    createdAt: dateTimeFromFirestore(map['createdAt']),
    updatedAt: dateTimeFromFirestore(map['updatedAt']),
    createdBy: trimmedOrNull(map['createdBy']),
    updatedBy: trimmedOrNull(map['updatedBy']),
    nameTokens: stringListFrom(map['nameTokens']),
  );

  factory Product.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Product.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  /// Builds the SKU for a 1-based sequence number, e.g. `PRD-000007`
  /// (spec section 5.2). The sequence comes from a Firestore transaction on
  /// `businesses/{businessId}/counters/sku`, so it never depends on client
  /// time or on a client-side counter.
  static String skuForSequence(int sequence) =>
      '${ProductLimits.skuPrefix}'
      '${sequence.toString().padLeft(ProductLimits.skuSequenceDigits, '0')}';

  /// Full document payload. Always writes every field, including explicit
  /// `null`s, so the stored shape stays stable and complete for the security
  /// rules to validate.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'businessId': businessId,
    'ownerId': ownerId,
    'name': name,
    'nameLower': nameLower,
    'nameTokens': nameTokens,
    'sku': sku,
    'skuLower': skuLower,
    'barcode': barcode,
    'categoryId': categoryId,
    'categoryName': categoryName,
    'description': description,
    'unit': unit,
    'purchasePrice': purchasePrice,
    'sellingPrice': sellingPrice,
    'stockQuantity': stockQuantity,
    // Transient adjustment link: only the stock-adjustment transaction
    // sets this (paired movement required by rules); every normal
    // full-document write emits null so it never lingers.
    'stockAdjustmentId': null,
    'lowStockThreshold': lowStockThreshold,
    'imageUrl': imageUrl,
    'imagePublicId': imagePublicId,
    'imageFormat': imageFormat,
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'imageResourceType': imageResourceType,
    'isActive': isActive,
    'isPublic': isPublic,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(updatedAt),
    'createdBy': createdBy ?? '',
    'updatedBy': updatedBy ?? '',
  };

  /// Payload for `set()` on a new document. Audit fields are stamped with the
  /// server timestamp and the acting user so they cannot be spoofed.
  ///
  /// [documentId], [businessId] and [ownerId] are stamped from the
  /// authorized write context (generated id + path business + business
  /// document owner) — never from form state — so `data.id == productId`,
  /// `data.businessId == businessId` and the owner derivation all hold
  /// under `firestore.rules`.
  Map<String, dynamic> toCreateMap({
    required String uid,
    required String documentId,
    required String businessId,
    required String ownerId,
    required FieldValue serverTimestamp,
  }) {
    final Map<String, dynamic> data = toMap();
    // Always regenerate tokens from the canonical (trimmed) name so a
    // stale token list can never reach Firestore, and stay within the
    // 24-entry rules limit.
    data['nameTokens'] = buildNameTokens(name);
    data['id'] = documentId;
    data['businessId'] = businessId;
    data['ownerId'] = ownerId;
    data['createdAt'] = serverTimestamp;
    data['updatedAt'] = serverTimestamp;
    data['createdBy'] = uid;
    data['updatedBy'] = uid;
    return data;
  }

  /// Payload for `update()` on an existing document. `createdAt`/`createdBy`
  /// are omitted so they survive the merge untouched, which is also what the
  /// security rules require.
  ///
  /// [businessId]/[ownerId] are stamped from the authorized context and
  /// must equal the stored values; the rules freeze both fields.
  Map<String, dynamic> toUpdateMap({
    required String uid,
    required String businessId,
    required String ownerId,
    required FieldValue serverTimestamp,
  }) {
    final Map<String, dynamic> data = toMap()
      ..remove('createdAt')
      ..remove('createdBy');
    return <String, dynamic>{
      ...data,
      'businessId': businessId,
      'ownerId': ownerId,
      'updatedAt': serverTimestamp,
      'updatedBy': uid,
    };
  }

  /// Copy with individual fields replaced.
  ///
  /// Note: because nullable fields cannot distinguish "not supplied" from
  /// "clear this field", use the form-to-model mapper when clearing
  /// `barcode`, `categoryId`, `categoryName`, `description` or `imageUrl`.
  Product copyWith({
    String? businessId,
    String? ownerId,
    String? name,
    String? sku,
    String? barcode,
    String? categoryId,
    String? categoryName,
    String? description,
    String? unit,
    double? purchasePrice,
    double? sellingPrice,
    int? stockQuantity,
    int? lowStockThreshold,
    String? imageUrl,
    String? imagePublicId,
    String? imageFormat,
    int? imageWidth,
    int? imageHeight,
    String? imageResourceType,
    bool? isActive,
    bool? isPublic,
    DateTime? updatedAt,
    String? updatedBy,
    List<String>? nameTokens,
  }) => Product(
    id: id,
    businessId: businessId ?? this.businessId,
    ownerId: ownerId ?? this.ownerId,
    name: name ?? this.name,
    sku: sku ?? this.sku,
    barcode: barcode ?? this.barcode,
    categoryId: categoryId ?? this.categoryId,
    categoryName: categoryName ?? this.categoryName,
    description: description ?? this.description,
    unit: unit ?? this.unit,
    purchasePrice: purchasePrice ?? this.purchasePrice,
    sellingPrice: sellingPrice ?? this.sellingPrice,
    stockQuantity: stockQuantity ?? this.stockQuantity,
    lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
    imageUrl: imageUrl ?? this.imageUrl,
    imagePublicId: imagePublicId ?? this.imagePublicId,
    imageFormat: imageFormat ?? this.imageFormat,
    imageWidth: imageWidth ?? this.imageWidth,
    imageHeight: imageHeight ?? this.imageHeight,
    imageResourceType: imageResourceType ?? this.imageResourceType,
    isActive: isActive ?? this.isActive,
    isPublic: isPublic ?? this.isPublic,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    createdBy: createdBy,
    updatedBy: updatedBy ?? this.updatedBy,
    nameTokens: nameTokens ?? this.nameTokens,
  );

  /// Copy that applies a new name and keeps the derived search fields in
  /// sync. Prefer this over [copyWith] whenever the name changes.
  Product withName(String newName) => Product(
    id: id,
    businessId: businessId,
    ownerId: ownerId,
    name: newName,
    sku: sku,
    barcode: barcode,
    categoryId: categoryId,
    categoryName: categoryName,
    description: description,
    unit: unit,
    purchasePrice: purchasePrice,
    sellingPrice: sellingPrice,
    stockQuantity: stockQuantity,
    lowStockThreshold: lowStockThreshold,
    imageUrl: imageUrl,
    imagePublicId: imagePublicId,
    imageFormat: imageFormat,
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    imageResourceType: imageResourceType,
    isActive: isActive,
    isPublic: isPublic,
    createdAt: createdAt,
    updatedAt: updatedAt,
    createdBy: createdBy,
    updatedBy: updatedBy,
    nameTokens: buildNameTokens(newName),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Product &&
          other.id == id &&
          other.businessId == businessId &&
          other.ownerId == ownerId &&
          other.name == name &&
          other.sku == sku &&
          other.barcode == barcode &&
          other.categoryId == categoryId &&
          other.categoryName == categoryName &&
          other.description == description &&
          other.unit == unit &&
          other.purchasePrice == purchasePrice &&
          other.sellingPrice == sellingPrice &&
          other.stockQuantity == stockQuantity &&
          other.lowStockThreshold == lowStockThreshold &&
          other.imageUrl == imageUrl &&
          other.imagePublicId == imagePublicId &&
          other.imageFormat == imageFormat &&
          other.imageWidth == imageWidth &&
          other.imageHeight == imageHeight &&
          other.imageResourceType == imageResourceType &&
          other.isActive == isActive &&
          other.isPublic == isPublic &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.createdBy == createdBy &&
          other.updatedBy == updatedBy;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    businessId,
    ownerId,
    name,
    sku,
    barcode,
    categoryId,
    categoryName,
    description,
    unit,
    purchasePrice,
    sellingPrice,
    stockQuantity,
    lowStockThreshold,
    imageUrl,
    imagePublicId,
    imageFormat,
    imageWidth,
    imageHeight,
    imageResourceType,
    isActive,
    isPublic,
    createdAt,
    updatedAt,
    createdBy,
    updatedBy,
  ]);

  @override
  String toString() =>
      'Product(id: $id, name: $name, sku: $sku, isActive: $isActive)';
}
