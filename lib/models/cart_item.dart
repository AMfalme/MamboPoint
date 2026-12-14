import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// A single line item in a guest shopping cart.
///
/// Keeps a snapshot of the product at the time it was added so the cart
/// remains consistent even if the product's price or stock changes later.
/// Prices are re-validated server-side at checkout — the client never sets
/// or trusts totals.
@immutable
class CartItem {
  const CartItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unit,
    required this.sellingPrice,
    required this.quantity,
    this.imageUrl,
    this.stockQuantity = 0,
  });

  final String productId;
  final String productName;
  final String sku;
  final String unit;
  final double sellingPrice;
  final int quantity;
  final String? imageUrl;
  final int stockQuantity;

  /// Line subtotal: price × quantity.
  double get subtotal => sellingPrice * quantity;

  /// Whether the requested quantity exceeds available stock.
  bool get exceedsStock => quantity > stockQuantity;

  CartItem copyWith({
    String? productId,
    String? productName,
    String? sku,
    String? unit,
    double? sellingPrice,
    int? quantity,
    String? imageUrl,
    int? stockQuantity,
  }) {
    return CartItem(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      sku: sku ?? this.sku,
      unit: unit ?? this.unit,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      quantity: quantity ?? this.quantity,
      imageUrl: imageUrl ?? this.imageUrl,
      stockQuantity: stockQuantity ?? this.stockQuantity,
    );
  }

  /// Serialises to JSON for local persistence.
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'productId': productId,
      'productName': productName,
      'sku': sku,
      'unit': unit,
      'sellingPrice': sellingPrice,
      'quantity': quantity,
      'imageUrl': imageUrl,
      'stockQuantity': stockQuantity,
    };
  }

  factory CartItem.fromMap(Map<String, dynamic> map) {
    return CartItem(
      productId: map['productId'] as String,
      productName: map['productName'] as String,
      sku: map['sku'] as String,
      unit: map['unit'] as String,
      sellingPrice: (map['sellingPrice'] as num).toDouble(),
      quantity: map['quantity'] as int,
      imageUrl: map['imageUrl'] as String?,
      stockQuantity: map['stockQuantity'] as int? ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CartItem &&
          productId == other.productId &&
          quantity == other.quantity &&
          sellingPrice == other.sellingPrice;

  @override
  int get hashCode => Object.hash(productId, quantity, sellingPrice);

  @override
  String toString() =>
      'CartItem(productId: $productId, name: $productName, qty: $quantity, price: $sellingPrice)';
}

/// The guest shopping cart: a collection of line items plus metadata.
@immutable
class ShoppingCart {
  const ShoppingCart({
    required this.items,
  });

  final List<CartItem> items;

  /// Number of distinct line items.
  int get itemCount => items.length;

  /// Total quantity of all items.
  int get totalQuantity => items.fold(0, (sum, item) => sum + item.quantity);

  /// Grand total of all line subtotals.
  double get total => items.fold(0, (sum, item) => sum + item.subtotal);

  /// Whether any item exceeds available stock.
  bool get hasStockIssues => items.any((item) => item.exceedsStock);

  ShoppingCart copyWith({List<CartItem>? items}) {
    return ShoppingCart(items: items ?? this.items);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShoppingCart &&
          listEquals(items, other.items);

  @override
  int get hashCode => Object.hashAll(items);

  @override
  String toString() => 'ShoppingCart(items: ${items.length}, total: $total)';
}

bool listEquals(List<CartItem> a, List<CartItem> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
