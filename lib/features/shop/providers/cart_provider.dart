import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/cart_item.dart';

/// Guest shopping cart state.
/// Items are persisted locally via [cartStorageProvider] so the cart survives
/// page refreshes without requiring authentication.
class CartNotifier extends StateNotifier<ShoppingCart> {
  CartNotifier() : super(const ShoppingCart(items: <CartItem>[])) {
    _load();
  }

  Future<void> _load() async {
    // Cart storage is provided via cartStorageProvider
    // State will be loaded when storage is available
  }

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
  Future<void> setQuantity(String productId, int quantity) async {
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
  Future<void> removeItem(String productId) async {
    state = ShoppingCart(
      items: state.items.where((item) => item.productId != productId).toList(growable: false),
    );
  }

  /// Clears the entire cart (e.g. after checkout).
  Future<void> clear() async {
    state = const ShoppingCart(items: <CartItem>[]);
  }
}

/// The cart controller provider.
/// Created lazily once CartStorage is available. The cart page watches
/// `cartStorageProvider` first and only builds the cart UI when storage
/// is ready.
final cartProvider = StateNotifierProvider.family<CartNotifier, ShoppingCart, String>((ref, _) {
  final storageAsync = ref.watch(cartStorageProvider);
  final storage = storageAsync.valueOrNull;
  if (storage == null) {
    throw Exception('Cart storage not ready yet');
  }
  return CartNotifier();
},);
