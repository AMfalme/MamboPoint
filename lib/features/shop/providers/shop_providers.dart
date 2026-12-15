import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../features/products/providers/product_list_provider.dart';
import '../../../models/product.dart';
import '../../../models/category.dart';
import '../data/order_repository.dart';
import '../data/cart_storage.dart';

// The public Shop is cross-business (collection-group): there is no
// single shop business id anymore. Dashboard reads stay tenant-scoped
// via requireBusinessIdProvider; the storefront reads only products
// that are active AND explicitly public.

// Cart storage provider, created once CartStorage is available.
final cartStorageProvider = FutureProvider<CartStorage>((ref) async {
  return await createCartStorage();
});

// OrderRepository provider for guest checkout.
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return OrderRepository(ref.watch(firestoreProvider));
});

// Public catalogue across all businesses, via the shared ProductReader
// (Firestore collection-group in production; preview reader in tests).
// Only active + publicly-visible products are returned.
//
// NOTE the return type: `FutureProvider<List<Product>>` — Riverpod
// already wraps the value in `AsyncValue<List<Product>>`. Declaring
// `FutureProvider<AsyncValue<List<Product>>>` (as before) double-wraps
// the state and forces consumers to dig through two layers; worse, an
// error thrown by the repository then surfaces as an *inner*
// AsyncError that outer-layer `when` callbacks silently map to an
// empty list — a permission/index failure looked exactly like "no
// public products". Errors now propagate to the provider's own
// AsyncError so the Shop page can show its (draggable) error state.
final productAsyncProvider = FutureProvider<List<Product>>((ref) async {
  final repository = ref.watch(productReaderProvider);
  try {
    return await repository.fetchPublicProducts();
  } catch (error, stackTrace) {
    // Diagnostic: log with the Firebase code before rethrowing so the
    // failing operation is attributable even though the UI stays
    // user-friendly. The repository maps to AppException (code kept).
    logError(
      error,
      stackTrace,
      context: 'ShopProviders.productAsync [diagnostic]',
    );
    rethrow;
  }
});

// Categories shown as storefront filters, derived from the visible
// public products themselves (cross-business category documents are
// per-business, so there is no single category list to read). Chips use
// the product's denormalized categoryName snapshot.
final categoryAsyncProvider = FutureProvider<AsyncValue<List<Category>>>((
  ref,
) async {
  // `productAsyncProvider` is now a plain FutureProvider<List<…>>:
  // `.future` resolves to the list itself (and throws the original
  // error if the public load failed — category chips then simply
  // stay hidden while the products error state shows).
  final List<Product> products = await ref.watch(productAsyncProvider.future);
  final Map<String, Category> byId = <String, Category>{};
  for (final Product product in products) {
    final String? categoryId = product.categoryId;
    if (categoryId == null || categoryId.isEmpty) continue;
    byId.putIfAbsent(
      categoryId,
      () => Category(id: categoryId, name: product.categoryLabel),
    );
  }
  final List<Category> categories = byId.values.toList()
    ..sort(
      (Category a, Category b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
  return AsyncValue<List<Category>>.data(categories);
});
