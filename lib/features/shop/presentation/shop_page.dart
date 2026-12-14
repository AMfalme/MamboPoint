
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/category.dart';
import '../../../models/product.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../features/shop/providers/shop_providers.dart';
import '../../../features/shop/providers/cart_provider.dart';
import 'shop_product_card.dart';
import 'cart_page.dart';
import '../../../features/auth/presentation/login_page.dart';

/// Public storefront.
///
/// Visitors can browse products, search, filter by category,
/// and add products to their guest cart without authentication.
class ShopPage extends ConsumerStatefulWidget {
  const ShopPage({super.key});

  @override
  ConsumerState<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends ConsumerState<ShopPage> {
  String _searchQuery = '';
  String? _selectedCategoryId;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _runDebouncedSearch(String query) {
    _debounce?.cancel();

    _debounce = Timer(
      const Duration(milliseconds: 500),
      () {
        if (!mounted) return;

        setState(() {
          _searchQuery = query.trim().toLowerCase();
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cartNotifier = ref.read(cartProvider.notifier);

    // Watch providers before accessing their values.
    final productsAsync = ref.watch(productAsyncProvider);
    final categoriesAsync = ref.watch(categoryAsyncProvider);
    final userAsync = ref.watch(authStateChangesProvider);

    // Handle authentication states safely.
    // Visitors can browse without signing in.
    final bool showLogin = userAsync.when(
      data: (user) => user == null,
      loading: () => false,
      error: (_, __) => false,
    );

  final List<Product> products =
    productsAsync.when(
      data: (innerAsync) => innerAsync.when(
        data: (items) => items,
        loading: () => <Product>[],
        error: (_, __) => <Product>[],
      ),
      loading: () => <Product>[],
      error: (_, __) => <Product>[],
    );

final List<Category> categories =
    categoriesAsync.when(
      data: (innerAsync) => innerAsync.when(
        data: (items) => items,
        loading: () => <Category>[],
        error: (_, __) => <Category>[],
      ),
      loading: () => <Category>[],
      error: (_, __) => <Category>[],
    );
    // Filter products by search query and selected category.
    final List<Product> filteredProducts = products.where((product) {
      final name = product.name.toLowerCase();
      final sku = product.sku.toLowerCase();

      final matchesSearch = _searchQuery.isEmpty ||
          name.contains(_searchQuery) ||
          sku.contains(_searchQuery);

      // Category filtering is applied only when the product model
      // exposes a categoryId. Verify the field in product.dart.
      final matchesCategory = _selectedCategoryId == null ||
          product.categoryId == _selectedCategoryId;

      return matchesSearch && matchesCategory;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('MamboPoint Store'),
        actions: [
          IconButton(
            tooltip: 'Shopping Cart',
            icon: const Icon(Icons.shopping_cart),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const CartPage(),
                ),
              );
            },
          ),

          // Login/Register link for unauthenticated visitors.
          if (showLogin)
            TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const LoginPage(),
                  ),
                );
              },
              child: const Text('Login / Register'),
            ),
        ],
      ),

      body: CustomScrollView(
        slivers: [
          // Search bar.
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: _runDebouncedSearch,
                decoration: InputDecoration(
                  hintText: 'Search products...',
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _debounce?.cancel();

                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                ),
              ),
            ),
          ),

          // Category filters.
          if (categories.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _CategoryFilterChip(
                      selected: _selectedCategoryId == null,
                      onSelected: () {
                        setState(() {
                          _selectedCategoryId = null;
                        });
                      },
                      label: const Text('All'),
                    ),
                    ...categories.map(
                      (category) => _CategoryFilterChip(
                        selected:
                            _selectedCategoryId == category.id,
                        onSelected: () {
                          setState(() {
                            _selectedCategoryId = category.id;
                          });
                        },
                        label: Text(category.name),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Loading state.
          if (productsAsync.isLoading ||
    (productsAsync.hasValue && productsAsync.requireValue.isLoading))
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )

          // Error state.
          else if (productsAsync.hasError ||
    (productsAsync.hasValue && productsAsync.requireValue.hasError))
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 48,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Unable to load products.',
                        style: TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () {
                          ref.invalidate(productAsyncProvider);
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            )

          // Empty state.
          else if (filteredProducts.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text('No products found.'),
              ),
            )

          // Products grid.
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverGrid.builder(
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 0.75,
                ),
                itemCount: filteredProducts.length,
                itemBuilder: (context, index) {
                  final product = filteredProducts[index];

                  return ShopProductCard(
                    product: product,
                    onAddToCart: (product) {
                      cartNotifier.addItem(
                        productId: product.id,
                        productName: product.name,
                        sku: product.sku,
                        unit: product.unit ?? '',
                        sellingPrice: product.sellingPrice,
                        imageUrl: product.imageUrl,
                        stockQuantity: product.stockQuantity,
                      );

                      AppSnack.success(
                        context,
                        'Added ${product.name} to cart',
                      );
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  final bool selected;
  final VoidCallback onSelected;
  final Widget label;

  const _CategoryFilterChip({
    required this.selected,
    required this.onSelected,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return FilterChip(
      label: label,
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: scheme.primaryContainer,
      disabledColor: scheme.surface,
      checkmarkColor: scheme.onPrimaryContainer,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      labelPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 2,
      ),
      backgroundColor: scheme.surface,
      side: selected
          ? BorderSide(
              color: scheme.primary,
              width: 2,
            )
          : BorderSide(
              color: scheme.outline,
              width: 1,
            ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }
}
