import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_converters.dart';

/// How the customer paid. Persisted values match `firestore.rules`.
enum PaymentMethod {
  mpesa('mpesa', 'M-PESA'),
  cash('cash', 'Cash');

  const PaymentMethod(this.value, this.label);

  /// Value stored in Firestore (`sales/{saleId}.paymentMethod`).
  final String value;

  /// Human-readable label for the UI/success message.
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
///
/// * [recorded] - payment details captured but not independently
///   verified. M-PESA sales use this: the confirmation code is stored
///   for manual verification/reconciliation, never claimed as verified.
/// * [completed] - cash accepted and checkout completed (cash needs no
///   external verification).
enum PaymentStatus {
  recorded('recorded'),
  completed('completed');

  const PaymentStatus(this.value);

  /// Value stored in Firestore (`sales/{saleId}.paymentStatus`).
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

/// Immutable payment facts captured at checkout, persisted flat on the
/// sale document (the rules pin the exact key set).
///
/// Invariants enforced by the factories:
/// * cash: `amountReceived >= amountDue > 0`, `changeGiven` derived,
///   status `completed`, code `null`;
/// * mpesa: `amountReceived == amountDue`, `changeGiven == 0`,
///   status `recorded` (unverified manual reference), code trimmed +
///   uppercased, 5-32 letters/digits.
class SalePayment {
  const SalePayment({
    required this.method,
    required this.amountDue,
    required this.amountReceived,
    required this.changeGiven,
    required this.status,
    this.mpesaTransactionCode,
  });

  /// Cash payment. Throws [ArgumentError] on invalid amounts - callers
  /// validate in the form first, so this is a programming-error guard.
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

  /// M-PESA payment recorded by confirmation code (unverified).
  /// [rawCode] is trimmed and uppercased; must be 5-32 letters/digits.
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
      // Recorded, never "verified": automated confirmation is not
      // implemented; the code is kept for manual reconciliation.
      status: PaymentStatus.recorded,
      mpesaTransactionCode: code,
    );
  }

  /// Normalizes a confirmation code as typed/pasted by the customer.
  static String normalizeMpesaCode(String raw) => raw.trim().toUpperCase();

  /// 5-32 characters, letters and digits only (after normalization).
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

  /// Uppercase M-PESA confirmation code; `null` for cash.
  final String? mpesaTransactionCode;

  /// Flat fields written onto the sale document.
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
    // Legacy sales (written before payment capture) parse as zeroed
    // cash/recorded so history reads never crash.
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
    required this.payment,
    this.currency = 'KES',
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

  /// How this sale was paid (see [SalePayment]).
  final SalePayment payment;

  /// ISO-4217 currency stamped from the business document at
  /// checkout (never hard-coded per sale beyond the legacy default).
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
