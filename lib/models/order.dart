import 'package:equatable/equatable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:meta/meta.dart';
import '../core/utils/firestore_converters.dart';

/// A guest checkout order submitted to the server.
///
/// The server validates prices, stock and totals before accepting the order.
/// The client submits only what it legitimately knows: what the customer
/// wants to buy and their contact/delivery details.
@immutable
class OrderSubmission {
  const OrderSubmission({
    required this.customerName,
    required this.customerPhone,
    this.customerEmail,
    this.deliveryAddress,
    required this.items,
    required this.total,
  });

  /// Customer's full name (required).
  final String customerName;

  /// Customer's phone number (required, e.g. for M-Pesa notifications).
  final String customerPhone;

  /// Customer's email address (optional).
  final String? customerEmail;

  /// Optional delivery address for delivery orders.
  final String? deliveryAddress;

  /// Cart line items: product id, quantity. Prices are looked up server-side.
  final List<CartLineItem> items;

  /// Client-calculated total, re-validated server-side before acceptance.
  final double total;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'customerName': customerName,
      'customerPhone': customerPhone,
      if (customerEmail != null) 'customerEmail': customerEmail,
      if (deliveryAddress != null) 'deliveryAddress': deliveryAddress,
      'items': items.map((item) => item.toMap()).toList(),
      'total': total,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'pending',
    };
  }
}

/// A single line item submitted with an order.
@immutable
class CartLineItem {
  const CartLineItem({
    required this.productId,
    required this.quantity,
  });

  final String productId;
  final int quantity;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'productId': productId,
      'quantity': quantity,
    };
  }
}

/// An order stored in Firestore after successful checkout.
@immutable
class Order {
  const Order({
    required this.id,
    required this.businessId,
    required this.customerName,
    required this.customerPhone,
    this.customerEmail,
    this.deliveryAddress,
    required this.items,
    required this.total,
    required this.status,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String businessId;
  final String customerName;
  final String customerPhone;
  final String? customerEmail;
  final String? deliveryAddress;
  final List<OrderItem> items;
  final double total;
  final String status; // pending, paid, fulfilled, cancelled
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Order.fromMap(String id, Map<String, dynamic> map) {
    return Order(
      id: id,
      businessId: map['businessId'] as String,
      customerName: map['customerName'] as String,
      customerPhone: map['customerPhone'] as String,
      customerEmail: map['customerEmail'] as String?,
      deliveryAddress: map['deliveryAddress'] as String?,
      items: (map['items'] as List?)
          ?.map((item) => OrderItem.fromMap(item))
          .toList(growable: false) ??
          const <OrderItem>[],
      total: (map['total'] as num).toDouble(),
      status: map['status'] as String,
      createdAt: dateTimeFromFirestore(map['createdAt']),
      updatedAt: dateTimeFromFirestore(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'businessId': businessId,
      'customerName': customerName,
      'customerPhone': customerPhone,
      if (customerEmail != null) 'customerEmail': customerEmail,
      if (deliveryAddress != null) 'deliveryAddress': deliveryAddress,
      'items': items.map((item) => item.toMap()).toList(),
      'total': total,
      'status': status,
      'createdAt': timestampFromFirestore(createdAt),
      'updatedAt': timestampFromFirestore(updatedAt),
    };
  }
}

/// A line item in a stored order.
@immutable
class OrderItem {
  const OrderItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
  });

  final String productId;
  final String productName;
  final String sku;
  final String unit;
  final int quantity;
  final double unitPrice;

  double get lineTotal => unitPrice * quantity;

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    return OrderItem(
      productId: map['productId'] as String,
      productName: map['productName'] as String,
      sku: map['sku'] as String,
      unit: map['unit'] as String,
      quantity: map['quantity'] as int,
      unitPrice: (map['unitPrice'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'productId': productId,
      'productName': productName,
      'sku': sku,
      'unit': unit,
      'quantity': quantity,
      'unitPrice': unitPrice,
    };
  }
}
