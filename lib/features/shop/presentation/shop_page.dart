import 'dart:async';
import "../../../models/category.dart";
import "../../../models/product.dart";

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_snack.dart';
import '../../../features/shop/providers/shop_providers.dart';
import '../../../features/shop/providers/cart_provider.dart';
import 'shop_product_card.dart';
import 'cart_page.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';

/// Public storefront: browse products, search, filter by category,
/// and add items to a guest cart.
/// Unauthenticated visitors can browse and shop without signing in.
class ShopPage extends ConsumerStatefulWidget {
  const ShopPage({super.key});

  @override
  ConsumerState<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends ConsumerState<ShopPage> {
  String _searchQuery = '';
  String? _selectedCategoryId;
  Timer? _debounce;

  // Providers for the shop storefront
  static const _shopBusinessId = 'preview-business';

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _runDebouncedSearch(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      setState(() {
        _searchQuery = query;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final cartNotifier = ref.read(cartProvider.notifier);

    // Fetch products and categories from shop data layer
    final categoriesAsync = ref.watch(categoryAsyncProvider);
    final productsAsync = ref.watch(productAsyncProvider);

    // Get the actual product and category lists if loaded
    final List<Product> products = productsAsync.value!.value!.toList();
    final List<Category> categories = categoriesAsync.value!.value!.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('MamboPoint Store'),
        actions: [
          IconButton(
            icon: const Icon(Icons.shopping_cart),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CartPage()),
              );
            },
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          // Search bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextField(
                onChanged: _runDebouncedSearch,
                decoration: const InputDecoration(
                  hintText: 'Search products...',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ),

          // Categories filter
          if (categories.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Wrap(
                  spacing: 8.0,
                  runSpacing: 4.0,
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
                        selected: _selectedCategoryId == category.id!,
                        onSelected: () {
                          setState(() {
                            _selectedCategoryId = category.id;
                          });
                        },
                        label: Text(category.name!),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Products grid
          SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 0.75,
            ),
            itemCount: products.length,
            itemBuilder: (context, index) {
              final product = products[index];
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
      disabledColor: scheme.surfaceVariant,
      checkmarkColor: scheme.onPrimaryContainer,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      backgroundColor: scheme.surface,
      side: selected
          ? BorderSide(color: scheme.primary, width: 2)
          : BorderSide(color: scheme.outline, width: 1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }
}
