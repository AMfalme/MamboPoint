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

  final String label;
}

/// A product sold by a business.
///
/// Document: `businesses/{businessId}/products/{productId}`
class Product {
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
    this.stockMovementId,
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
  final String businessId;
  final String ownerId;
  final String name;
  final String sku;
  final String? barcode;
  final String? categoryId;
  final String? categoryName;
  final String? description;
  final String unit;
  final double purchasePrice;
  final double sellingPrice;
  final int stockQuantity;
  final int lowStockThreshold;
  final String? imageUrl;
  final String? imagePublicId;
  final String? imageFormat;
  final int? imageWidth;
  final int? imageHeight;
  final String? imageResourceType;
  final bool isActive;
  final bool isPublic;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;
  final String? updatedBy;

  /// ID of the inventory movement associated with the latest stock receipt.
  final String? stockMovementId;

  /// Lowercase word prefixes persisted for array-contains search.
  final List<String> nameTokens;

  String get nameLower => normalizeName(name);

  String get skuLower => normalizeSku(sku);

  StockStatus get stockStatus {
    if (stockQuantity <= 0) return StockStatus.outOfStock;
    if (lowStockThreshold > 0 && stockQuantity <= lowStockThreshold) {
      return StockStatus.lowStock;
    }
    return StockStatus.inStock;
  }

  double get estimatedMargin => sellingPrice - purchasePrice;

  double? get marginPercentage {
    if (sellingPrice <= 0) return null;
    return (estimatedMargin / sellingPrice) * 100;
  }

  bool get isBelowCost => sellingPrice < purchasePrice;

  bool get isPubliclyVisible => isActive && isPublic;

  bool get hasImage => (imageUrl ?? '').trim().isNotEmpty;

  bool get hasCloudinaryImage => (imagePublicId ?? '').trim().isNotEmpty;

  bool get hasBarcode => (barcode ?? '').trim().isNotEmpty;

  String get categoryLabel => (categoryName ?? '').trim().isEmpty
      ? 'Uncategorised'
      : categoryName!.trim();

  bool matchesQuery(String query) {
    final String needle = query.trim().toLowerCase();
    if (needle.isEmpty) return true;
    if (name.toLowerCase().contains(needle)) return true;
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
    stockMovementId: trimmedOrNull(map['stockMovementId']),
    nameTokens: stringListFrom(map['nameTokens']),
  );

  factory Product.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Product.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  static String skuForSequence(int sequence) =>
      '${ProductLimits.skuPrefix}'
      '${sequence.toString().padLeft(ProductLimits.skuSequenceDigits, '0')}';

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
    'stockAdjustmentId': null,
    'stockMovementId': stockMovementId,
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

  Map<String, dynamic> toCreateMap({
    required String uid,
    required String documentId,
    required String businessId,
    required String ownerId,
    required FieldValue serverTimestamp,
  }) {
    final Map<String, dynamic> data = toMap();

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
    String? stockMovementId,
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
    stockMovementId: stockMovementId ?? this.stockMovementId,
    nameTokens: nameTokens ?? this.nameTokens,
  );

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
    stockMovementId: stockMovementId,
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
          other.updatedBy == updatedBy &&
          other.stockMovementId == stockMovementId;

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
    stockMovementId,
  ]);

  @override
  String toString() =>
      'Product(id: $id, name: $name, sku: $sku, isActive: $isActive)';
}