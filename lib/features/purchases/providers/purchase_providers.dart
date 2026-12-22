import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/product.dart';
import '../../../models/supplier.dart';
import '../data/purchase_models.dart';
import '../data/supplier_repository.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../features/auth/providers/session_providers.dart';
import '../data/purchase_repository.dart';

// [Supplier] provider that returns all active suppliers for the active business.
// Reads from Firestore so a supplier created in the purchase form or the
// Suppliers page appears immediately in the purchase form's picker.
final StreamProvider<List<Supplier>> suppliersProvider =
    StreamProvider<List<Supplier>>((ref) {
  final String businessId = ref.watch(requireBusinessIdProvider);
  return ref
      .watch(supplierRepositoryProvider)
      .watchSuppliers(businessId: businessId, includeInactive: false);
});

/// All suppliers (active + inactive) for the Suppliers management page,
/// so deactivated suppliers stay visible and reactivatable.
final StreamProvider<List<Supplier>> businessSuppliersProvider =
    StreamProvider<List<Supplier>>((ref) {
  final String businessId = ref.watch(requireBusinessIdProvider);
  return ref
      .watch(supplierRepositoryProvider)
      .watchSuppliers(businessId: businessId, includeInactive: true);
});

final Provider<SupplierRepository> supplierRepositoryProvider =
    Provider<SupplierRepository>(
  (ref) => SupplierRepository(ref.watch(firestoreProvider)),
);


// ---------------------------------------------------------------------------
// Purchase history
// ---------------------------------------------------------------------------

final purchaseHistoryProvider = StreamProvider<List<Purchase>>((ref) {
  final businessId = ref.watch(requireBusinessIdProvider);
  final repository = ref.watch(purchaseRepositoryProvider);

  return repository.watchPurchases(businessId);
});
// ---------------------------------------------------------------------------
// Add Purchase form state
// ---------------------------------------------------------------------------

/// The state managed by the [addPurchaseNotifier] notifier.
class AddPurchaseState {
  AddPurchaseState({
    this.supplier,
    required this.date,
    this.products = const <PurchaseProductLine>[],
    this.isLoading = false,
    this.isSaving = false,
    this.error,
  });

  /// Selected supplier (may be null if none chosen yet).
  final dynamic supplier;

  /// Purchase date, defaults to today.
  final DateTime date;

  /// Selected products with quantities and buying prices.
  final List<PurchaseProductLine> products;

  /// Whether the form is currently loading data.
  final bool isLoading;

  /// Whether the form is currently saving.
  final bool isSaving;

  /// Optional error message.
  final String? error;

  AddPurchaseState copyWith({
    dynamic supplier,
    DateTime? date,
    List<PurchaseProductLine>? products,
    bool? isLoading,
    bool? isSaving,
    String? error,
  }) => AddPurchaseState(
    supplier: supplier ?? this.supplier,
    date: date ?? this.date,
    products: products ?? this.products,
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    error: error ?? this.error,
  );
}

/// One product line in the purchase form – product + quantity + buying price.
class PurchaseProductLine {
  const PurchaseProductLine({
    required this.product,
    required this.quantity,
    required this.buyingPrice,
  });

  final Product product;
  final int quantity;
  final double buyingPrice;

  double get subtotal => buyingPrice * quantity;

  PurchaseProductLine copyWith({
    Product? product,
    int? quantity,
    double? buyingPrice,
  }) => PurchaseProductLine(
    product: product ?? this.product,
    quantity: quantity ?? this.quantity,
    buyingPrice: buyingPrice ?? this.buyingPrice,
  );

  PurchaseLineItem toLineItem() => PurchaseLineItem(
    productId: product.id,
    productName: product.name,
    sku: product.sku,
    unit: product.unit,
    quantity: quantity,
    buyingPrice: buyingPrice,
  );
}

// ---------------------------------------------------------------------------
// Add Purchase notifier provider
// ---------------------------------------------------------------------------

final addPurchaseProvider =
    NotifierProvider<AddPurchaseNotifier, AddPurchaseState>(
      AddPurchaseNotifier.new,
    );

class AddPurchaseNotifier extends Notifier<AddPurchaseState> {
  @override
  AddPurchaseState build() {
    return AddPurchaseState(date: DateTime.now());
  }

  /// Select a supplier from the available list.
  void setSupplier(dynamic supplier) {
    state = state.copyWith(supplier: supplier);
  }

  /// Set the purchase date.
  void setDate(DateTime date) {
    state = state.copyWith(date: date);
  }

  /// Add a product to the purchase line.
  /// Validates that the product is active and has stock.
  void addProduct(Product product, int quantity, double buyingPrice) {
    if (quantity < 1) return;
    if (buyingPrice < 0) return;
    
    if (!product.isActive) return;
        if (state.products.any((line) => line.product.id == product.id)) {
      return;
    }
    final line = PurchaseProductLine(
      product: product,
      quantity: quantity,
      buyingPrice: buyingPrice,
    );

    final updated = <PurchaseProductLine>[...state.products, line];
    state = state.copyWith(products: updated);
  }

  /// Remove a product line by product ID.
  void removeProduct(String productId) {
    final filtered = state.products
        .where((line) => line.product.id != productId)
        .toList(growable: false);
    state = state.copyWith(products: filtered);
  }

  /// Update the quantity of a product line by product ID.
  void updateQuantity(String productId, int quantity) {
    if (quantity < 1) {
      removeProduct(productId);
      return;
    }

    final updated = state.products
        .map((line) {
          if (line.product.id == productId) {
            return line.copyWith(quantity: quantity);
          }
          return line;
        })
        .toList(growable: false);

    state = state.copyWith(products: updated);
  }

  /// Update the buying price of a product line by product ID.
  void updateBuyingPrice(String productId, double buyingPrice) {
    if (buyingPrice < 0) return;

    final updated = state.products
        .map((line) {
          if (line.product.id == productId) {
            return line.copyWith(buyingPrice: buyingPrice);
          }
          return line;
        })
        .toList(growable: false);

    state = state.copyWith(products: updated);
  }

  /// Clear all products from the form.
  void clearProducts() {
    state = state.copyWith(products: const <PurchaseProductLine>[]);
  }

  /// Validation: checks that the form is valid and ready to save.
   /// Validation: checks that the form is valid and ready to save.
  bool get isValid {
    if (state.products.isEmpty) return false;

    for (final line in state.products) {
      if (line.quantity < 1) return false;
      if (!line.buyingPrice.isFinite || line.buyingPrice < 0) {
        return false;
      }
    }

    return true;
  }

  /// Calculates the subtotal (sum of all line subtotals).
  double get subtotal {
    return state.products.fold(0, (sum, line) => sum + line.subtotal);
  }

  /// Calculates the grand total (same as subtotal for purchases – no tax/shipping
  /// is modelled in this draft implementation).
  double get grandTotal => subtotal;

  /// Resets the form to its initial state.
  void reset() {
    state = AddPurchaseState(date: DateTime.now());
  }
}
