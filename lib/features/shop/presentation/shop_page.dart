import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/app_user.dart';
import '../../../models/category.dart';
import '../../../models/product.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../features/shop/providers/shop_providers.dart';
import '../../../features/shop/providers/cart_provider.dart';
import '../../auth/presentation/login_page.dart';
import '../../auth/presentation/signup_page.dart';
import '../../auth/providers/auth_providers.dart';
import '../../auth/providers/session_providers.dart';
import '../../business/presentation/create_business_page.dart';
import 'shop_product_card.dart';
import 'cart_page.dart';

/// Public storefront.
///
/// Visitors can browse products, search, filter by category,
/// and add products to their guest cart without authentication.
class ShopPage extends ConsumerStatefulWidget {
  const ShopPage({super.key, this.onOpenDashboard});

  /// Opens the private business dashboard. Supplied by `MyApp` for the
  /// landing page; `null` (e.g. nested previews) hides the action.
  final VoidCallback? onOpenDashboard;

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

  /// Public product details.
  ///
  /// Deliberately *not* the internal POS `ProductDetailsPage`: that screen
  /// shows purchase price and margin, which must never be exposed to
  /// shoppers. This dialog only shows storefront-safe fields.
  void _showProductDetails(Product product) {
    final bool inStock = product.stockQuantity > 0;

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(product.name),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  product.description?.isNotEmpty == true
                      ? product.description!
                      : 'No product description available.',
                ),
                const SizedBox(height: 16),
                Text(
                  'Price: ${CurrencyFormatter.format(product.sellingPrice)}',
                ),
                const SizedBox(height: 8),
                Text(
                  'Availability: ${inStock ? 'In stock' : 'Out of stock'}'
                  ' (${CurrencyFormatter.formatQuantity(product.stockQuantity)}'
                  ' ${product.unit})',
                ),
                const SizedBox(height: 8),
                Text('Category: ${product.categoryLabel}'),
                const SizedBox(height: 8),
                Text('SKU: ${product.sku}'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
            if (inStock)
              FilledButton(
                onPressed: () {
                  ref
                      .read(cartProvider.notifier)
                      .addItem(
                        productId: product.id,
                        productName: product.name,
                        sku: product.sku,
                        unit: product.unit,
                        sellingPrice: product.sellingPrice,
                        imageUrl: product.imageUrl,
                        stockQuantity: product.stockQuantity,
                      );
                  Navigator.of(dialogContext).pop();
                  AppSnack.success(context, 'Added ${product.name} to cart');
                },
                child: const Text('Add to Cart'),
              ),
          ],
        );
      },
    );
  }

  void _runDebouncedSearch(String query) {
    _debounce?.cancel();

    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;

      setState(() {
        _searchQuery = query.trim().toLowerCase();
      });
    });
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

    // Authorised business users get a clear way into their dashboard.
    // Customers are shoppers only, so they keep the guest actions hidden
    // once signed in without being offered the private area.
    final bool showDashboard =
        widget.onOpenDashboard != null &&
        isBusinessUserRole(ref.watch(currentUserRoleProvider));

    // Business owners who have not created a business yet (e.g. they
    // cancelled during registration) can start setup from here. This
    // does not apply to customers or signed-out visitors.
    final bool showCreateBusiness =
        widget.onOpenDashboard != null && ref.watch(needsBusinessSetupProvider);

    // productAsyncProvider is now a plain FutureProvider<List<Product>>:
    // a single-layer AsyncValue. Errors surface here as the provider's
    // own AsyncError (handled by the error sliver below) instead of
    // being silently swallowed into an empty list. categoryAsyncProvider
    // still returns AsyncValue-wrapped data by design (it derives from
    // the products future), so its inner unwrap stays.
    final List<Product> products = productsAsync.when(
      data: (items) => items,
      loading: () => <Product>[],
      error: (_, __) => <Product>[],
    );

    final List<Category> categories = categoriesAsync.when(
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

      final matchesSearch =
          _searchQuery.isEmpty ||
          name.contains(_searchQuery) ||
          sku.contains(_searchQuery);

      // Category filtering is applied only when the product model
      // exposes a categoryId. Verify the field in product.dart.
      final matchesCategory =
          _selectedCategoryId == null ||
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
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const CartPage()));
            },
          ),

          // Sign In / Register for unauthenticated visitors.
          if (showLogin) ...<Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const LoginPage()));
              },
              child: const Text('Sign In'),
            ),
            TextButton(
              onPressed: () async {
                final String? createdBusinessId = await Navigator.of(context)
                    .push<String>(
                      MaterialPageRoute<String>(
                        builder: (_) => const SignupPage(),
                      ),
                    );

                // A business owner who just finished registration +
                // business creation lands on their dashboard.
                if (createdBusinessId != null && context.mounted) {
                  widget.onOpenDashboard?.call();
                }
              },
              child: const Text('Register'),
            ),
          ],

          // Create-business action for owners who still need setup.
          if (showCreateBusiness)
            TextButton.icon(
              onPressed: () async {
                final String? businessId = await Navigator.of(context)
                    .push<String>(
                      MaterialPageRoute<String>(
                        builder: (_) => const CreateBusinessPage(),
                      ),
                    );
                if (businessId != null && context.mounted) {
                  widget.onOpenDashboard?.call();
                }
              },
              icon: const Icon(Icons.store_outlined, size: 18),
              label: const Text('Create business'),
            ),

          // Dashboard link for authorised business users.
          if (showDashboard)
            TextButton.icon(
              onPressed: widget.onOpenDashboard,
              icon: const Icon(Icons.dashboard_outlined, size: 18),
              label: const Text('Dashboard'),
            ),

          // Sign out for any signed-in user (customers especially, who have
          // no private sidebar to reach logout from).
          if (userAsync.value != null)
            PopupMenuButton<String>(
              tooltip: 'Account',
              icon: const Icon(Icons.account_circle),
              onSelected: (value) async {
                if (value != 'logout') return;
                await ref.read(authRepositoryProvider).signOut();
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  enabled: false,
                  child: _ShopAccountLabel(
                    user: ref.read(currentUserProfileProvider).value,
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout, size: 18),
                      SizedBox(width: 12),
                      Text('Logout'),
                    ],
                  ),
                ),
              ],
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
                        selected: _selectedCategoryId == category.id,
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

          // Loading state. (productAsyncProvider is single-layer now:
          // no inner AsyncValue to dig into.)
          if (productsAsync.isLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          // Error state. The message is the mapped, user-safe copy
          // (permission vs connection vs missing-index stay
          // distinguishable in the debug log, never verbatim here).
          else if (productsAsync.hasError)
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
                      Text(
                        mapError(
                          productsAsync.error!,
                          fallbackMessage: 'Unable to load products.',
                        ).userMessage,
                        style: const TextStyle(fontSize: 16),
                        textAlign: TextAlign.center,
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
              child: Center(child: Text('No products found.')),
            )
          // Products grid.
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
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
                    onTap: () => _showProductDetails(product),
                    onAddToCart: (product) {
                      cartNotifier.addItem(
                        productId: product.id,
                        productName: product.name,
                        sku: product.sku,
                        unit: product.unit,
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

class _ShopAccountLabel extends StatelessWidget {
  const _ShopAccountLabel({this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final AppUser? account = user;
    final String name = account?.displayName.isNotEmpty == true
        ? account!.displayName
        : (account?.email.isNotEmpty == true ? account!.email : 'Account');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (account != null && account.email.isNotEmpty)
          Text(
            account.email,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      backgroundColor: scheme.surface,
      side: selected
          ? BorderSide(color: scheme.primary, width: 2)
          : BorderSide(color: scheme.outline, width: 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }
}
