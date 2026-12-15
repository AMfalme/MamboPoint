import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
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
final cartStorageProvider =
    FutureProvider<CartStorage>((ref) async {
  return await createCartStorage();
});

// OrderRepository provider for guest checkout.
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return OrderRepository(ref.watch(firestoreProvider));
});

// Public catalogue across all businesses, via the shared ProductReader
// (Firestore collection-group in production; preview reader in tests).
// Only active + publicly-visible products are returned.
final productAsyncProvider = FutureProvider<AsyncValue<List<Product>>>((ref) async {
  final repository = ref.watch(productReaderProvider);
  try {
    final List<Product> products = await repository.fetchPublicProducts();
    return AsyncValue.data(products);
  } catch (e, stackTrace) {
    return AsyncError(e, stackTrace);
  }
});

// Categories shown as storefront filters, derived from the visible
// public products themselves (cross-business category documents are
// per-business, so there is no single category list to read). Chips use
// the product's denormalized categoryName snapshot.
final categoryAsyncProvider =
    FutureProvider<AsyncValue<List<Category>>>((ref) async {
      final AsyncValue<List<Product>> productsAsync =
          await ref.watch(productAsyncProvider.future);
      return productsAsync.whenData((List<Product> products) {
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
        return categories;
      });
    });
