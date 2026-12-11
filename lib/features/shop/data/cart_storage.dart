import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/cart_item.dart';

/// Key under which the guest cart is persisted in SharedPreferences.
const String _cartPrefsKey = 'mambopoint_guest_cart';

/// Persists the guest shopping cart locally so it survives page refreshes
/// and app restarts without requiring a user account.
///
/// The cart is stored as JSON under a single SharedPreferences key. Each
/// item is serialised with [CartItem.toMap] / [CartItem.fromMap].
class CartStorage {
  CartStorage(this._prefs);

  final SharedPreferences _prefs;

  /// Reads the persisted cart, or an empty cart if none exists.
  ShoppingCart load() {
    final String? json = _prefs.getString(_cartPrefsKey);
    if (json == null || json.isEmpty) return const ShoppingCart(items: <CartItem>[]);

    try {
      final List<dynamic> decoded = jsonDecode(json) as List<dynamic>;
      final List<CartItem> items =
          decoded.map((item) => CartItem.fromMap(item as Map<String, dynamic>)).toList();
      return ShoppingCart(items: items);
    } catch (e) {
      // Corrupt cart data — start fresh rather than crash.
      return const ShoppingCart(items: <CartItem>[]);
    }
  }

  /// Persists the cart to local storage.
  Future<void> save(ShoppingCart cart) async {
    final String json = jsonEncode(cart.items.map((item) => item.toMap()).toList());
    await _prefs.setString(_cartPrefsKey, json);
  }

  /// Clears the persisted cart (e.g. after checkout).
  Future<void> clear() async {
    await _prefs.remove(_cartPrefsKey);
  }
}

/// Creates a [CartStorage] backed by SharedPreferences.
Future<CartStorage> createCartStorage() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return CartStorage(prefs);
}
