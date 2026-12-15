import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../features/products/data/category_repository.dart';
import '../../../features/products/providers/product_list_provider.dart';
import '../../../models/product.dart';
import '../../../models/category.dart';
import '../data/order_repository.dart';
import '../data/cart_storage.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';

// Shop business ID constant
const _shopBusinessId = 'preview-business';

// Cart storage provider, created once CartStorage is available.
final cartStorageProvider =
    FutureProvider<CartStorage>((ref) async {
  return await createCartStorage();
});

// OrderRepository provider for guest checkout.
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return OrderRepository(ref.watch(firestoreProvider));
});

// Business ID for the shop storefront.
final shopBusinessIdProvider = Provider<String>((ref) {
  return 'preview-business';
});

// Product async value provider for the shop storefront.
final productAsyncProvider = FutureProvider<AsyncValue<List<Product>>>((ref) async {
  // Reuse the shared ProductReader (Firestore in production, the in-memory
  // preview reader in tests/preview) instead of constructing a repository
  // directly, so overrides actually apply to the Shop.
  final repository = ref.watch(productReaderProvider);
  try {
    final result = await repository.fetchProducts(
      businessId: _shopBusinessId,
      // Public storefront: only active products may be read anonymously,
      // so the query must constrain `isActive == true` server-side (this
      // is also what the Firestore public-read rule requires).
      filter: ProductFilter(status: ProductStatusFilter.active),
      cursor: null,
    );
    return AsyncValue.data(result.products);
  } catch (e, stackTrace) {
    return AsyncError(e, stackTrace);
  }
});

// Category async value provider for the shop storefront.
final categoryAsyncProvider = FutureProvider<AsyncValue<List<Category>>>((ref) async {
  final repository = CategoryRepository(ref.watch(firestoreProvider));
  try {
    final result = await repository.fetchCategories(
      businessId: _shopBusinessId,
      includeInactive: false,
    );
    return AsyncValue.data(result);
  } catch (e, stackTrace) {
    return AsyncError(e, stackTrace);
  }
});
