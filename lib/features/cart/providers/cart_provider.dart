import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/product.dart';

/// One line of the in-progress sale.
///
/// The unit price is captured when the line is created rather than read back
/// from [Product] later, so editing a product mid-sale cannot silently change
/// what the customer is being charged.
class CartLine {
  const CartLine({required this.product, required this.quantity});

  final Product product;
  final int quantity;

  double get unitPrice => product.sellingPrice;

  double get lineTotal => unitPrice * quantity;

  CartLine copyWith({int? quantity}) =>
      CartLine(product: product, quantity: quantity ?? this.quantity);
}

/// The open transaction for the current till session.
///
/// Deliberately UI-only state: it lives in memory, is never written to
/// Firestore as a document, and resets when the app restarts. Completing
/// a sale (sale + stock + movements) is handled by the Sales module at
/// checkout; this notifier only owns the *in-progress* lines.
///
/// The cart is stamped with the business it was started for
/// ([businessId]) the first time a line is added. Lines can never mix
/// businesses: adding a product while another business is active
/// replaces the cart, so a checkout can never span tenants.
class CartNotifier extends Notifier<List<CartLine>> {
  /// Business this cart belongs to; null while the cart is empty.
  String? _businessId;

  /// The business the current cart belongs to, if any.
  String? get businessId => _businessId;

  @override
  List<CartLine> build() => const <CartLine>[];

  /// Binds the cart to [businessId] when the first line is added.
  /// Returns false (and does not mutate) when the cart already belongs
  /// to a different business — callers should clear first.
  bool _bindBusiness(String businessId) {
    if (businessId.trim().isEmpty) return false;
    if (_businessId != null && _businessId != businessId) return false;
    _businessId = businessId;
    return true;
  }

  void _resetIfEmpty() {
    if (state.isEmpty) _businessId = null;
  }

  /// Adds one unit of [product] for [businessId], merging into the
  /// existing line when present.
  ///
  /// Ignores inactive and out-of-stock products, caps the resulting
  /// quantity at the product's current stock snapshot, and refuses
  /// lines from a different business than the cart's current one.
  /// Returns [true] when a unit was added, [false] when blocked
  /// (inactive, out of stock, wrong business, or stock cap reached).
  bool add(Product product, {required String businessId}) {
    if (!product.isActive) return false;
    if (product.stockQuantity <= 0) return false;
    if (!_bindBusiness(businessId)) return false;

    final int index = state.indexWhere(
      (CartLine line) => line.product.id == product.id,
    );

    if (index < 0) {
      state = <CartLine>[...state, CartLine(product: product, quantity: 1)];
      return true;
    }

    final CartLine line = state[index];
    if (line.quantity >= product.stockQuantity) return false; // Stock cap.
    state = <CartLine>[...state]
      ..[index] = line.copyWith(quantity: line.quantity + 1);
    return true;
  }

  /// Adds [quantity] units at once, used by the stepper's plus button.
  ///
  /// Returns [true] if at least one unit was added.
  bool addMany(Product product, int quantity, {required String businessId}) {
    bool added = false;
    for (int i = 0; i < quantity; i++) {
      if (add(product, businessId: businessId)) added = true;
    }
    return added;
  }

  /// Removes one unit, dropping the line when it reaches zero.
  void removeOne(String productId) {
    final int index = state.indexWhere(
      (CartLine line) => line.product.id == productId,
    );
    if (index < 0) return;

    final CartLine line = state[index];
    if (line.quantity <= 1) {
      state = <CartLine>[...state]..removeAt(index);
      _resetIfEmpty();
      return;
    }

    state = <CartLine>[...state]
      ..[index] = line.copyWith(quantity: line.quantity - 1);
  }

  /// Sets an absolute quantity, clamped to the line's stock snapshot.
  /// Values below one remove the line, which is what the stepper's minus
  /// button needs at a quantity of one.
  void setQuantity(String productId, int quantity) {
    if (quantity < 1) {
      remove(productId);
      return;
    }

    final int index = state.indexWhere(
      (CartLine line) => line.product.id == productId,
    );
    if (index < 0) return;

    final int cap = state[index].product.stockQuantity;
    final int clamped = quantity > cap ? cap : quantity;
    if (clamped < 1) {
      remove(productId);
      return;
    }

    state = <CartLine>[...state]
      ..[index] = state[index].copyWith(quantity: clamped);
  }

  void remove(String productId) {
    state = state
        .where((CartLine line) => line.product.id != productId)
        .toList(growable: false);
    _resetIfEmpty();
  }

  void clear() {
    state = const <CartLine>[];
    _businessId = null;
  }
}

final NotifierProvider<CartNotifier, List<CartLine>> cartProvider =
    NotifierProvider<CartNotifier, List<CartLine>>(CartNotifier.new);

/// Total number of units in the cart — what the badge counts.
final Provider<int> cartCountProvider = Provider<int>((Ref ref) {
  return ref
      .watch(cartProvider)
      .fold<int>(0, (int sum, CartLine line) => sum + line.quantity);
});

/// Number of distinct products in the cart.
final Provider<int> cartLineCountProvider = Provider<int>((Ref ref) {
  return ref.watch(cartProvider).length;
});

/// The amount payable right now.
final Provider<double> cartTotalProvider = Provider<double>((Ref ref) {
  return ref
      .watch(cartProvider)
      .fold<double>(0, (double sum, CartLine line) => sum + line.lineTotal);
});

/// Whether anything has been added. Drives whether the transaction panel is
/// shown at all.
final Provider<bool> cartIsEmptyProvider = Provider<bool>((Ref ref) {
  return ref.watch(cartProvider).isEmpty;
});
