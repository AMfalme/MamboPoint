import '../../../core/utils/firestore_converters.dart';

/// How the purchase was paid (if payment was recorded).
enum PurchasePaymentMethod {
  cash('cash', 'Cash'),
  mpesa('mpesa', 'M-PESA');

  const PurchasePaymentMethod(this.value, this.label);

  final String value;
  final String label;
}

/// Immutable purchase line item: a product, quantity and buying price at the moment of purchase.
/// Persisted flat on the purchase document (the rules pin the exact key set).
class PurchaseLineItem {
  const PurchaseLineItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unit,
    required this.quantity,
    required this.buyingPrice,
  });

  final String productId;
  final String productName;
  final String sku;
  final String unit;
  final int quantity;
  final double buyingPrice;

  double get subtotal => buyingPrice * quantity;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'productId': productId,
      'productName': productName,
      'sku': sku,
      'unit': unit,
      'quantity': quantity,
      'buyingPrice': buyingPrice,
      'subtotal': subtotal,
    };
  }

  factory PurchaseLineItem.fromMap(Map<String, dynamic> map) =>
      PurchaseLineItem(
        productId: stringOrEmpty(map['productId']),
        productName: stringOrEmpty(map['productName']),
        sku: stringOrEmpty(map['sku']),
        unit: stringOrEmpty(map['unit']),
        quantity: intFrom(map['quantity']),
        buyingPrice: doubleFrom(map['buyingPrice']),
      );
}

/// A draft or received purchase.
///
/// Document: `businesses/{businessId}/purchases/{purchaseId}`
///
/// A draft purchase does NOT affect inventory quantities.
/// Inventory is updated only when the purchase is received.
class Purchase {
  const Purchase({
    required this.id,
    required this.businessId,
    required this.supplierName,
    required this.supplierContact,
    required this.date,
    required this.items,
    required this.subtotal,
    required this.grandTotal,
    this.status = 'draft',
    this.currency = 'KES',
    this.notes,
    this.paidBy,
    this.createdAt,
    this.updatedAt,
    this.receivedAt,
    this.receivedBy,
  });

  final String id;
  final String businessId;
  final String supplierName;
  final String? supplierContact;
  final DateTime date;
  final List<PurchaseLineItem> items;
  final double subtotal;
  final double grandTotal;

  /// Purchase lifecycle: draft or received.
  final String status;

  final String currency;
  final String? notes;
  final String? paidBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Server timestamp recording when inventory was received.
  final DateTime? receivedAt;

  /// UID of the user who confirmed receipt of the purchase.
  final String? receivedBy;

  factory Purchase.fromMap(String id, Map<String, dynamic> map) => Purchase(
    id: id,
    businessId: stringOrEmpty(map['businessId']),
    supplierName: stringOrEmpty(map['supplierName']),
    supplierContact: trimmedOrNull(map['supplierContact']),
    date:
        (map['date'] != null ? dateTimeFromFirestore(map['date']) : null) ??
        DateTime.now(),
    items:
        (map['items'] as List<dynamic>?)
            ?.map(
              (dynamic item) =>
                  PurchaseLineItem.fromMap(item as Map<String, dynamic>),
            )
            .toList(growable: false) ??
        const <PurchaseLineItem>[],
    subtotal: doubleFrom(map['subtotal']),
    grandTotal: doubleFrom(map['grandTotal']),
    status: stringOrEmpty(map['status']),
    currency: _currencyOrDefault(map['currency']),
    notes: trimmedOrNull(map['notes']),
    paidBy: trimmedOrNull(map['paidBy']),
    createdAt: dateTimeFromFirestore(map['createdAt']),
    updatedAt: dateTimeFromFirestore(map['updatedAt']),
    receivedAt: dateTimeFromFirestore(map['receivedAt']),
    receivedBy: trimmedOrNull(map['receivedBy']),
  );

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'businessId': businessId,
      'supplierName': supplierName,
      'supplierContact': supplierContact,
      'date': timestampFromFirestore(date),
      'items': items.map((PurchaseLineItem item) => item.toMap()).toList(),
      'subtotal': subtotal,
      'grandTotal': grandTotal,
      'status': status,
      'currency': currency,
      if (notes != null) 'notes': notes,
      if (paidBy != null) 'paidBy': paidBy,
      'createdAt': timestampFromFirestore(createdAt),
      'updatedAt': timestampFromFirestore(updatedAt),
      'receivedAt': timestampFromFirestore(receivedAt),
      'receivedBy': receivedBy,
    };
  }

  Purchase copyWith({
    String? id,
    String? businessId,
    String? supplierName,
    String? supplierContact,
    DateTime? date,
    List<PurchaseLineItem>? items,
    double? subtotal,
    double? grandTotal,
    String? status,
    String? currency,
    String? notes,
    String? paidBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? receivedAt,
    String? receivedBy,
  }) => Purchase(
    id: id ?? this.id,
    businessId: businessId ?? this.businessId,
    supplierName: supplierName ?? this.supplierName,
    supplierContact: supplierContact ?? this.supplierContact,
    date: date ?? this.date,
    items: items ?? this.items,
    subtotal: subtotal ?? this.subtotal,
    grandTotal: grandTotal ?? this.grandTotal,
    status: status ?? this.status,
    currency: currency ?? this.currency,
    notes: notes ?? this.notes,
    paidBy: paidBy ?? this.paidBy,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    receivedAt: receivedAt ?? this.receivedAt,
    receivedBy: receivedBy ?? this.receivedBy,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Purchase &&
          id == other.id &&
          businessId == other.businessId &&
          supplierName == other.supplierName &&
          date == other.date &&
          items == other.items &&
          subtotal == other.subtotal &&
          grandTotal == other.grandTotal &&
          status == other.status &&
          receivedAt == other.receivedAt &&
          receivedBy == other.receivedBy;

  @override
  int get hashCode => Object.hash(
    id,
    businessId,
    supplierName,
    date,
    items,
    subtotal,
    grandTotal,
    status,
    receivedAt,
    receivedBy,
  );

  String get formattedDate => '${date.day}/${date.month}/${date.year}';
}

String _currencyOrDefault(Object? value) {
  final String code = stringOrEmpty(value).toUpperCase();
  return code.length == 3 ? code : 'KES';
}