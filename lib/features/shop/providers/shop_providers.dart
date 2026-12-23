import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../features/products/providers/product_list_provider.dart';
import '../../../models/product.dart';
import '../../../models/category.dart';
import '../data/order_repository.dart';
import '../data/cart_storage.dart';

// The public Shop is cross-business (collection-group): there is no
// single shop business ID anymore. Dashboard reads stay tenant-scoped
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
// Only active + publicly visible products are returned.
//
// Riverpod automatically wraps the FutureProvider result in
// AsyncValue<List<Product>>. Errors propagate to the provider's
// AsyncError state so the Shop page can display an appropriate error.
final productAsyncProvider = FutureProvider<List<Product>>((ref) async {
  final repository = ref.watch(productReaderProvider);

  try {
    return await repository.fetchPublicProducts();
  } catch (error, stackTrace) {
    // Diagnostic logging preserves the original error for debugging.
    logError(
      error,
      stackTrace,
      context: 'ShopProviders.productAsync [diagnostic]',
    );

    rethrow;
  }
});

// Categories shown as storefront filters are derived from publicly
// visible products. Category documents are business-specific, so there
// is no single category collection to query across all businesses.
//
// The product's denormalized categoryLabel is used as the category name.
final categoryAsyncProvider = FutureProvider<List<Category>>((ref) async {
  final products = await ref.watch(productAsyncProvider.future);

  final Map<String, Category> byId = <String, Category>{};

  for (final product in products) {
    final String? categoryId = product.categoryId;

    if (categoryId == null || categoryId.isEmpty) {
      continue;
    }

    byId.putIfAbsent(
      categoryId,
      () => Category(
        id: categoryId,
        name: product.categoryLabel,
      ),
    );
  }

  final List<Category> categories = byId.values.toList()
    ..sort(
      (Category a, Category b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

  return categories;
});
