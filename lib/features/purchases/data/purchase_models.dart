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

/// A draft or completed purchase.
/// Document: `businesses/{businessId}/purchases/{purchaseId}`
///
/// Invariants enforced by the form:
/// * Supplier must be selected.
/// * At least one product line must be added.
/// * Quantity must be > 0 for every line.
/// * Buying price must be >= 0 for every line.
///
/// A draft purchase must NOT affect inventory quantities.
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
  });

  final String id;
  final String businessId;
  final String supplierName;
  final String? supplierContact;
  final DateTime date;
  final List<PurchaseLineItem> items;
  final double subtotal;
  final double grandTotal;
  final String status; // draft, submitted
  final String currency;
  final String? notes;
  final String? paidBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Purchase.fromMap(String id, Map<String, dynamic> map) => Purchase(
    id: id,
    businessId: stringOrEmpty(map['businessId']),
    supplierName: stringOrEmpty(map['supplierName']),
    supplierContact: stringOrEmpty(map['supplierContact']),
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
          status == other.status;

  @override
  int get hashCode => Object.hash(
    id,
    businessId,
    supplierName,
    date,
    items,
    subtotal,
    grandTotal,
  );

  String get formattedDate => '${date.day}/${date.month}/${date.year}';
}

String _currencyOrDefault(Object? value) {
  final String code = stringOrEmpty(value).toUpperCase();
  return code.length == 3 ? code : 'KES';
}
