import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_converters.dart';

/// How the customer paid. Persisted values match `firestore.rules`.
enum PaymentMethod {
  mpesa('mpesa', 'M-PESA'),
  cash('cash', 'Cash');

  const PaymentMethod(this.value, this.label);

  final String value;
  final String label;

  static PaymentMethod? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final PaymentMethod method in PaymentMethod.values) {
      if (method.value == needle) return method;
    }
    return null;
  }
}

/// Lifecycle of a recorded payment.
enum PaymentStatus {
  recorded('recorded'),
  completed('completed');

  const PaymentStatus(this.value);

  final String value;

  static PaymentStatus? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final PaymentStatus status in PaymentStatus.values) {
      if (status.value == needle) return status;
    }
    return null;
  }
}

/// Immutable payment facts captured at checkout.
class SalePayment {
  const SalePayment({
    required this.method,
    required this.amountDue,
    required this.amountReceived,
    required this.changeGiven,
    required this.status,
    this.mpesaTransactionCode,
  });

  factory SalePayment.cash({
    required double amountDue,
    required double amountReceived,
  }) {
    if (amountDue <= 0) {
      throw ArgumentError.value(amountDue, 'amountDue', 'must be > 0');
    }
    if (amountReceived <= 0 || amountReceived < amountDue) {
      throw ArgumentError.value(
        amountReceived,
        'amountReceived',
        'must be >= amountDue',
      );
    }
    return SalePayment(
      method: PaymentMethod.cash,
      amountDue: amountDue,
      amountReceived: amountReceived,
      changeGiven: amountReceived - amountDue,
      status: PaymentStatus.completed,
    );
  }

  factory SalePayment.mpesa({
    required double amountDue,
    required String rawCode,
  }) {
    final String code = normalizeMpesaCode(rawCode);
    if (!isValidMpesaCode(code)) {
      throw ArgumentError.value(
        rawCode,
        'rawCode',
        'M-PESA confirmation code must be 5-32 letters/digits',
      );
    }
    if (amountDue <= 0) {
      throw ArgumentError.value(amountDue, 'amountDue', 'must be > 0');
    }
    return SalePayment(
      method: PaymentMethod.mpesa,
      amountDue: amountDue,
      amountReceived: amountDue,
      changeGiven: 0,
      status: PaymentStatus.recorded,
      mpesaTransactionCode: code,
    );
  }

  static String normalizeMpesaCode(String raw) => raw.trim().toUpperCase();

  static bool isValidMpesaCode(String normalized) =>
      normalized.length >= minMpesaCodeLength &&
      normalized.length <= maxMpesaCodeLength &&
      RegExp(r'^[A-Z0-9]+$').hasMatch(normalized);

  static const int minMpesaCodeLength = 5;
  static const int maxMpesaCodeLength = 32;

  final PaymentMethod method;
  final double amountDue;
  final double amountReceived;
  final double changeGiven;
  final PaymentStatus status;
  final String? mpesaTransactionCode;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'paymentMethod': method.value,
    'amountDue': amountDue,
    'amountReceived': amountReceived,
    'changeGiven': changeGiven,
    'mpesaTransactionCode': mpesaTransactionCode,
    'paymentStatus': status.value,
  };

  factory SalePayment.fromMap(Map<String, dynamic> map) {
    final PaymentMethod? method = PaymentMethod.tryParse(
      map['paymentMethod'] as String?,
    );
    final PaymentStatus? status = PaymentStatus.tryParse(
      map['paymentStatus'] as String?,
    );

    return SalePayment(
      method: method ?? PaymentMethod.cash,
      amountDue: doubleFrom(map['amountDue']),
      amountReceived: doubleFrom(map['amountReceived']),
      changeGiven: doubleFrom(map['changeGiven']),
      status: status ?? PaymentStatus.recorded,
      mpesaTransactionCode: trimmedOrNull(map['mpesaTransactionCode']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SalePayment &&
          other.method == method &&
          other.amountDue == amountDue &&
          other.amountReceived == amountReceived &&
          other.changeGiven == changeGiven &&
          other.status == status &&
          other.mpesaTransactionCode == mpesaTransactionCode;

  @override
  int get hashCode => Object.hash(
    method,
    amountDue,
    amountReceived,
    changeGiven,
    status,
    mpesaTransactionCode,
  );

  @override
  String toString() =>
      'SalePayment(${method.value}, due: $amountDue, '
      'received: $amountReceived, change: $changeGiven, '
      'status: ${status.value}, code: $mpesaTransactionCode)';
}

/// One completed POS sale.
class Sale {
  const Sale({
    required this.id,
    required this.businessId,
    required this.items,
    required this.total,
    required this.itemCount,
    required this.totalQuantity,
    required this.soldBy,
    required this.payment,
    this.currency = 'KES',
    this.createdAt,
  });

  final String id;
  final String businessId;
  final List<SaleItem> items;
  final double total;
  final int itemCount;
  final int totalQuantity;
  final String soldBy;
  final SalePayment payment;
  final String currency;
  final DateTime? createdAt;

  factory Sale.fromMap(String id, Map<String, dynamic> map) => Sale(
    id: id,
    businessId: stringOrEmpty(map['businessId']),
    items:
        (map['items'] as List<dynamic>?)
            ?.map(
              (dynamic item) => SaleItem.fromMap(item as Map<String, dynamic>),
            )
            .toList(growable: false) ??
        const <SaleItem>[],
    total: doubleFrom(map['total']),
    itemCount: intFrom(map['itemCount']),
    totalQuantity: intFrom(map['totalQuantity']),
    soldBy: stringOrEmpty(map['soldBy']),
    payment: SalePayment.fromMap(map),
    currency: _currencyOrDefault(map['currency']),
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
    ...payment.toMap(),
    'currency': currency,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(createdAt),
    'createdBy': soldBy,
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
          other.soldBy == soldBy &&
          other.payment == payment &&
          other.currency == currency;

  @override
  int get hashCode => Object.hash(
    id,
    businessId,
    total,
    itemCount,
    totalQuantity,
    soldBy,
    payment,
    currency,
  );

  @override
  String toString() =>
      'Sale(id: $id, businessId: $businessId, total: $total, '
      'items: $itemCount, qty: $totalQuantity, soldBy: $soldBy, '
      'payment: ${payment.method.value}/${payment.status.value})';
}

String _currencyOrDefault(Object? value) {
  final String code = stringOrEmpty(value).toUpperCase();
  return code.length == 3 ? code : 'KES';
}

/// One line of a completed sale.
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

/// Kind of manual stock adjustment.
enum AdjustmentType {
  increase('increase'),
  decrease('decrease'),
  correction('correction');

  const AdjustmentType(this.value);

  final String value;

  static AdjustmentType? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final AdjustmentType type in AdjustmentType.values) {
      if (type.value == needle) return type;
    }
    return null;
  }
}

/// Why stock was adjusted manually.
enum AdjustmentReason {
  openingStock('opening_stock', 'Opening stock'),
  physicalCount('physical_count', 'Physical count correction'),
  damaged('damaged', 'Damaged goods'),
  lost('lost', 'Lost or missing stock'),
  internalUse('internal_use', 'Internal consumption'),
  replacement('replacement', 'Damaged inventory replacement'),
  other('other', 'Other');

  const AdjustmentReason(this.value, this.label);

  final String value;
  final String label;

  static AdjustmentReason? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final AdjustmentReason reason in AdjustmentReason.values) {
      if (reason.value == needle) return reason;
    }
    return null;
  }

  static List<AdjustmentReason> forType(AdjustmentType type) => switch (type) {
    AdjustmentType.increase => <AdjustmentReason>[
      AdjustmentReason.openingStock,
      AdjustmentReason.physicalCount,
      AdjustmentReason.replacement,
      AdjustmentReason.other,
    ],
    AdjustmentType.decrease => <AdjustmentReason>[
      AdjustmentReason.damaged,
      AdjustmentReason.lost,
      AdjustmentReason.physicalCount,
      AdjustmentReason.internalUse,
      AdjustmentReason.other,
    ],
    AdjustmentType.correction => <AdjustmentReason>[
      AdjustmentReason.physicalCount,
      AdjustmentReason.other,
    ],
  };
}

/// Pure adjustment math shared by the form preview and repository.
({int delta, int resulting})? computeAdjustment({
  required int previousStock,
  required AdjustmentType type,
  required int entered,
}) {
  if (previousStock < 0) return null;

  switch (type) {
    case AdjustmentType.increase:
      if (entered < 1) return null;
      return (delta: entered, resulting: previousStock + entered);

    case AdjustmentType.decrease:
      if (entered < 1 || entered > previousStock) return null;
      return (delta: -entered, resulting: previousStock - entered);

    case AdjustmentType.correction:
      if (entered < 0) return null;
      final int delta = entered - previousStock;
      if (delta == 0) return null;
      return (delta: delta, resulting: entered);
  }
}

/// One stock change caused by a sale, manual adjustment or purchase receipt.
///
/// Document:
/// `businesses/{businessId}/inventory_movements/{movementId}`
///
/// Each movement is an append-only audit record written atomically with its
/// corresponding stock change. Sale, adjustment and purchase-specific fields
/// retain their separate document shapes.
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
    this.previousStock,
    this.adjustmentType,
    this.reasonCode,
    this.notes,
    this.reference,
    this.purchaseId,
  });

  static const String reasonSale = 'sale';
  static const String reasonAdjustment = 'adjustment';
  static const String reasonPurchaseReceived = 'purchase_received';

  final String id;
  final String businessId;
  final String productId;
  final String saleId;
  final int quantityDelta;
  final int resultingStock;
  final String reason;
  final String createdBy;
  final DateTime? createdAt;

  final int? previousStock;
  final AdjustmentType? adjustmentType;
  final AdjustmentReason? reasonCode;
  final String? notes;
  final String? reference;

  /// Purchase document that caused this stock movement.
  final String? purchaseId;

  bool get isAdjustment => reason == reasonAdjustment;
  bool get isSale => reason == reasonSale;
  bool get isPurchaseReceived => reason == reasonPurchaseReceived;

  factory InventoryMovement.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) => InventoryMovement.fromMap(
    doc.id,
    doc.data() ?? const <String, dynamic>{},
  );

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
        previousStock: map['previousStock'] is int
            ? map['previousStock'] as int
            : null,
        adjustmentType: AdjustmentType.tryParse(
          map['adjustmentType'] as String?,
        ),
        reasonCode: AdjustmentReason.tryParse(map['reasonCode'] as String?),
        notes: trimmedOrNull(map['notes']),
        reference: trimmedOrNull(map['reference']),
        purchaseId: trimmedOrNull(map['purchaseId']),
      );

  Map<String, dynamic> toMap() {
    final Map<String, dynamic> map = <String, dynamic>{
      'id': id,
      'businessId': businessId,
      'productId': productId,
      'saleId': isAdjustment || isPurchaseReceived ? null : saleId,
      'quantityDelta': quantityDelta,
      'resultingStock': resultingStock,
      'reason': reason,
      'createdBy': createdBy,
      'createdAt': timestampFromFirestore(createdAt),
    };

    if (isAdjustment || isPurchaseReceived) {
      map['previousStock'] = previousStock;
    }

    if (isAdjustment) {
      map['adjustmentType'] = adjustmentType?.value;
      map['reasonCode'] = reasonCode?.value;
      map['notes'] = notes;
      map['reference'] = reference;
    }

    if (isPurchaseReceived) {
      map['purchaseId'] = purchaseId;
    }

    return map;
  }

  @override
  String toString() =>
      'InventoryMovement($productId delta=$quantityDelta '
      'resulting=$resultingStock reason=$reason sale=$saleId '
      'purchase=$purchaseId)';
}