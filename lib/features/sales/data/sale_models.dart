import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_converters.dart';

/// One completed POS sale.
///
/// Document: `businesses/{businessId}/sales/{saleId}`
///
/// Items are historical snapshots (name/SKU/unit/unit price at the moment
/// of sale), so later product edits never rewrite sale history — the
/// same approach `OrderItem` already uses for guest orders. Totals are
/// computed transactionally from Firestore product prices at checkout;
/// this model only *records* the outcome.
class Sale {
  const Sale({
    required this.id,
    required this.businessId,
    required this.items,
    required this.total,
    required this.itemCount,
    required this.totalQuantity,
    required this.soldBy,
    this.createdAt,
  });

  final String id;
  final String businessId;
  final List<SaleItem> items;

  /// Sum of line totals, computed inside the checkout transaction.
  final double total;

  /// Distinct product lines.
  final int itemCount;

  /// Total units sold.
  final int totalQuantity;

  /// Uid of the user who completed the sale.
  final String soldBy;

  final DateTime? createdAt;

  factory Sale.fromMap(String id, Map<String, dynamic> map) => Sale(
    id: id,
    businessId: stringOrEmpty(map['businessId']),
    items:
        (map['items'] as List<dynamic>?)
            ?.map(
              (dynamic item) =>
                  SaleItem.fromMap(item as Map<String, dynamic>),
            )
            .toList(growable: false) ??
        const <SaleItem>[],
    total: doubleFrom(map['total']),
    itemCount: intFrom(map['itemCount']),
    totalQuantity: intFrom(map['totalQuantity']),
    soldBy: stringOrEmpty(map['soldBy']),
    createdAt: dateTimeFromFirestore(map['createdAt']),
  );

  factory Sale.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Sale.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'businessId': businessId,
    'items': items.map((SaleItem item) => item.toMap()).toList(),
    'total': total,
    'itemCount': itemCount,
    'totalQuantity': totalQuantity,
    'soldBy': soldBy,
    'createdAt': timestampFromFirestore(createdAt),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Sale &&
          other.id == id &&
          other.businessId == businessId &&
          other.total == total &&
          other.itemCount == itemCount &&
          other.totalQuantity == totalQuantity &&
          other.soldBy == soldBy;

  @override
  int get hashCode =>
      Object.hash(id, businessId, total, itemCount, totalQuantity, soldBy);

  @override
  String toString() =>
      'Sale(id: $id, businessId: $businessId, total: $total, '
      'items: $itemCount, qty: $totalQuantity, soldBy: $soldBy)';
}

/// One line of a completed sale: a point-in-time product snapshot.
class SaleItem {
  const SaleItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unit,
    required this.unitPrice,
    required this.quantity,
  });

  final String productId;
  final String productName;
  final String sku;
  final String unit;

  /// Selling price read from Firestore inside the checkout transaction.
  final double unitPrice;

  final int quantity;

  double get lineTotal => unitPrice * quantity;

  factory SaleItem.fromMap(Map<String, dynamic> map) => SaleItem(
    productId: stringOrEmpty(map['productId']),
    productName: stringOrEmpty(map['productName']),
    sku: stringOrEmpty(map['sku']),
    unit: stringOrEmpty(map['unit']),
    unitPrice: doubleFrom(map['unitPrice']),
    quantity: intFrom(map['quantity']),
  );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'productId': productId,
    'productName': productName,
    'sku': sku,
    'unit': unit,
    'unitPrice': unitPrice,
    'quantity': quantity,
    'lineTotal': lineTotal,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SaleItem &&
          other.productId == productId &&
          other.productName == productName &&
          other.sku == sku &&
          other.unit == unit &&
          other.unitPrice == unitPrice &&
          other.quantity == quantity;

  @override
  int get hashCode =>
      Object.hash(productId, productName, sku, unit, unitPrice, quantity);

  @override
  String toString() =>
      'SaleItem($productId x$quantity @ $unitPrice = $lineTotal)';
}

/// One stock change caused by a sale.
///
/// Document: `businesses/{businessId}/inventory_movements/{movementId}`
///
/// Movements are append-only audit records written in the same
/// transaction as the sale and the stock decrement.
class InventoryMovement {
  const InventoryMovement({
    required this.id,
    required this.businessId,
    required this.productId,
    required this.saleId,
    required this.quantityDelta,
    required this.resultingStock,
    required this.reason,
    required this.createdBy,
    this.createdAt,
  });

  /// Reason recorded for sale-driven movements.
  static const String reasonSale = 'sale';

  final String id;
  final String businessId;
  final String productId;
  final String saleId;

  /// Negative for sales (stock leaving the shelf).
  final int quantityDelta;

  /// Stock on hand immediately after this movement.
  final int resultingStock;

  final String reason;
  final String createdBy;
  final DateTime? createdAt;

  factory InventoryMovement.fromMap(String id, Map<String, dynamic> map) =>
      InventoryMovement(
        id: id,
        businessId: stringOrEmpty(map['businessId']),
        productId: stringOrEmpty(map['productId']),
        saleId: stringOrEmpty(map['saleId']),
        quantityDelta: intFrom(map['quantityDelta']),
        resultingStock: intFrom(map['resultingStock']),
        reason: stringOrEmpty(map['reason']),
        createdBy: stringOrEmpty(map['createdBy']),
        createdAt: dateTimeFromFirestore(map['createdAt']),
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'businessId': businessId,
    'productId': productId,
    'saleId': saleId,
    'quantityDelta': quantityDelta,
    'resultingStock': resultingStock,
    'reason': reason,
    'createdBy': createdBy,
    'createdAt': timestampFromFirestore(createdAt),
  };

  @override
  String toString() =>
      'InventoryMovement($productId delta=$quantityDelta '
      'resulting=$resultingStock sale=$saleId)';
}
