import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../data/product_reader.dart';
import '../data/product_repository.dart';
import '../data/product_writer.dart';
import '../domain/product_filter.dart';
import '../domain/product_list_state.dart';

/// Firestore-backed reader, swappable in tests and in the emulator.
final Provider<ProductReader> productReaderProvider = Provider<ProductReader>(
  (ref) => ProductRepository(ref.watch(firestoreProvider)),
);

/// Firestore-backed writer for product management.
final Provider<ProductWriter> productWriterProvider = Provider<ProductWriter>(
  (ref) => ProductRepository(ref.watch(firestoreProvider)),
);

/// Holds the product list, its filter and its paging cursor.
class ProductListNotifier extends AsyncNotifier<ProductListState> {
  static const Duration searchDebounce = Duration(milliseconds: 300);

  static const int _maxAutoPages = 4;

  Timer? _debounce;

  int _requestToken = 0;

  @override
  Future<ProductListState> build() async {
    ref.onDispose(() => _debounce?.cancel());

    final String businessId = ref.watch(requireBusinessIdProvider);

    return _fetchFirstPage(
      businessId: businessId,
      filter: const ProductFilter(),
    );
  }

  ProductFilter get _filter =>
      state.value?.filter ?? const ProductFilter();

  ProductReader get _repository => ref.read(productReaderProvider);

  String get _businessId => ref.read(requireBusinessIdProvider);

  /// Updates the search query after a short debounce.
  void setQuery(String query) {
    if (query.trim() == _filter.query.trim()) return;

    _debounce?.cancel();

    _debounce = Timer(searchDebounce, () {
      unawaited(_load(_filter.withQuery(query)));
    });
  }

  /// Filters products by category.
  void setCategory(String? categoryId) {
    unawaited(_load(_filter.withCategory(categoryId)));
  }

  /// Filters products by status.
  void setStatus(ProductStatusFilter status) {
    unawaited(_load(_filter.withStatus(status)));
  }

  /// Filters products by stock availability.
  void setStock(ProductStockFilter stock) {
    unawaited(_load(_filter.withStock(stock)));
  }

  /// Changes product sorting.
  void setSort(ProductSortOrder sort) {
    unawaited(_load(_filter.withSort(sort)));
  }

  /// Clears all applied filters.
  void clearFilters() {
    unawaited(_load(_filter.cleared()));
  }

  /// Resets the product list to its default filter.
  void resetAll() {
    unawaited(_load(const ProductFilter()));
  }

  /// Reloads the current product list.
  Future<void> refresh() async {
    _debounce?.cancel();
    await _load(_filter);
  }

  /// Loads products using the supplied filter.
  ///
  /// Request tokens prevent older requests from overwriting newer results.
  Future<void> _load(ProductFilter filter) async {
    final int token = ++_requestToken;

    final ProductListState? previous = state.value;

    state = previous == null
        ? const AsyncValue<ProductListState>.loading()
        : AsyncValue<ProductListState>.data(
            previous.copyWith(isReloading: true),
          );

    final AsyncValue<ProductListState> result = await AsyncValue.guard(
      () => _fetchFirstPage(
        businessId: _businessId,
        filter: filter,
      ),
    );

    if (token != _requestToken) return;

    state = result;
  }

  /// Fetches the first page, automatically skipping empty pages when possible.
  Future<ProductListState> _fetchFirstPage({
    required String businessId,
    required ProductFilter filter,
  }) async {
    final List<Product> collected = <Product>[];

    Object? cursor;
    bool hasMore = false;

    for (int attempt = 0; attempt < _maxAutoPages; attempt++) {
      final ProductQueryResult page = await _repository.fetchProducts(
        businessId: businessId,
        filter: filter,
        cursor: cursor,
      );

      collected.addAll(page.products);

      cursor = page.cursor;
      hasMore = page.hasMore;

      if (collected.isNotEmpty || !hasMore) break;
    }

    return ProductListState(
      products: List<Product>.unmodifiable(collected),
      filter: filter,
      hasMore: hasMore,
      cursor: cursor,
    );
  }

  /// Loads the next page of products.
  Future<void> loadMore() async {
    final ProductListState? current = state.value;

    if (current == null || !current.canLoadMore || current.isLoadingMore) {
      return;
    }

    final int token = _requestToken;
    final String businessId = _businessId;

    state = AsyncValue<ProductListState>.data(
      current.copyWith(isLoadingMore: true),
    );

    try {
      final ProductQueryResult page = await _repository.fetchProducts(
        businessId: businessId,
        filter: current.filter,
        cursor: current.cursor,
      );

      // Ignore results from an outdated request.
      if (token != _requestToken) return;

      final ProductListState? latest = state.value;

      if (latest == null) return;

      state = AsyncValue<ProductListState>.data(
        latest.copyWith(
          products: <Product>[
            ...latest.products,
            ...page.products,
          ],
          hasMore: page.hasMore,
          cursor: page.cursor,
          isLoadingMore: false,
        ),
      );
    } catch (error, stackTrace) {
      if (token != _requestToken) return;

      logError(
        error,
        stackTrace,
        context: 'ProductListNotifier.loadMore',
      );

      final ProductListState? latest = state.value;

      if (latest != null) {
        state = AsyncValue<ProductListState>.data(
          latest.copyWith(isLoadingMore: false),
        );
      }

      throw mapError(
        error,
        fallbackMessage: ErrorMessages.loadProducts,
      );
    }
  }
}

/// The product list controller.
final AsyncNotifierProvider<ProductListNotifier, ProductListState>
productListProvider =
    AsyncNotifierProvider<ProductListNotifier, ProductListState>(
      ProductListNotifier.new,
    );

/// Products currently on screen.
final Provider<List<Product>> visibleProductsProvider = Provider<List<Product>>(
  (ref) => ref.watch(productListProvider).value?.products ?? const <Product>[],
);

/// Whether the signed-in user may manage products.
final Provider<bool> canManageProductsProvider = Provider<bool>(
  (ref) => ref.watch(currentUserRoleProvider)?.canManageProducts ?? false,
);

/// The filter currently applied to the product list.
final Provider<ProductFilter> productFilterProvider = Provider<ProductFilter>(
  (ref) =>
      ref.watch(productListProvider).value?.filter ?? const ProductFilter(),
);
