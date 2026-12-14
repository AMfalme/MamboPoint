import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/cart_item.dart';
import 'shop_providers.dart';

// Guest shopping cart state persisted locally via cartStorageProvider.
// The cart survives page refreshes without requiring authentication.
final cartProvider = NotifierProvider<CartNotifier, ShoppingCart>(CartNotifier.new);

// Guest shopping cart state.
class CartNotifier extends Notifier<ShoppingCart> {
  @override
  ShoppingCart build() => const ShoppingCart(items: <CartItem>[]);

  /// Adds [product] to the cart, or increments quantity if already present.
  /// [maxQuantity] caps the quantity at available stock.
  Future<void> addItem({
    required String productId,
    required String productName,
    required String sku,
    required String unit,
    required double sellingPrice,
    required String? imageUrl,
    required int stockQuantity,
  }) async {
    final existingIndex = state.items.indexWhere((item) => item.productId == productId);

    List<CartItem> updatedItems;
    if (existingIndex >= 0) {
      final existing = state.items[existingIndex];
      final newQuantity = existing.quantity + 1;
      if (newQuantity > stockQuantity) return;
      updatedItems = <CartItem>[
        for (int i = 0; i < state.items.length; i++)
          if (i == existingIndex)
            existing.copyWith(quantity: newQuantity)
          else
            state.items[i],
      ];
    } else {
      updatedItems = <CartItem>[
        ...state.items,
        CartItem(
          productId: productId,
          productName: productName,
          sku: sku,
          unit: unit,
          sellingPrice: sellingPrice,
          quantity: 1,
          imageUrl: imageUrl,
          stockQuantity: stockQuantity,
        ),
      ];
    }

    state = ShoppingCart(items: updatedItems);
  }

  /// Sets the quantity of [productId] to [quantity].
  /// Passing 0 removes the item.
  setQuantity(String productId, int quantity) {
    if (quantity < 0) return;

    if (quantity == 0) {
      state = ShoppingCart(
        items: state.items.where((item) => item.productId != productId).toList(growable: false),
      );
    } else {
      final existingIndex = state.items.indexWhere((item) => item.productId == productId);
      if (existingIndex < 0) return;

      final existing = state.items[existingIndex];
      if (quantity > existing.stockQuantity) return;

      state = ShoppingCart(
        items: <CartItem>[
          for (int i = 0; i < state.items.length; i++)
            if (i == existingIndex)
              existing.copyWith(quantity: quantity)
            else
              state.items[i],
        ],
      );
    }
  }

  /// Removes [productId] from the cart.
  removeItem(String productId) {
    state = ShoppingCart(
      items: state.items.where((item) => item.productId != productId).toList(growable: false),
    );
  }

  /// Clears the entire cart (e.g. after checkout).
  Future<void> clear() async {
    state = const ShoppingCart(items: <CartItem>[]);
  }
}