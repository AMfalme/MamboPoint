
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/product.dart';
import '../domain/product_filter.dart';
import '../providers/product_list_provider.dart';

/// Inventory overview dashboard.
///
/// Uses the global AppShell provided by MyApp.
/// Does not create its own Scaffold or AppBar.
class InventoryDashboardPage extends ConsumerWidget {
  const InventoryDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productState = ref.watch(productListProvider);

    return productState.when(
      loading: () => const Center(
        child: CircularProgressIndicator(),
      ),
      error: (error, stackTrace) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 40,
            ),
            const SizedBox(height: 12),
            const Text('Unable to load inventory'),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                ref.read(productListProvider.notifier).refresh();
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (state) {
        final List<Product> products = state.products;

        final int totalProducts = products.length;

        final int lowStockProducts = products
            .where((product) =>
                product.stockStatus == StockStatus.lowStock)
            .length;

        final int outOfStockProducts = products
            .where((product) =>
                product.stockStatus == StockStatus.outOfStock)
            .length;

        final double totalPurchaseValue = products.fold(
          0.0,
          (sum, product) =>
              sum + product.purchasePrice * product.stockQuantity,
        );

        final double totalSellingValue = products.fold(
          0.0,
          (sum, product) =>
              sum + product.sellingPrice * product.stockQuantity,
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final bool narrow = constraints.maxWidth < 600;

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Inventory Overview',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'Monitor your stock levels and inventory valuation.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                  ),

                  const SizedBox(height: 24),

                  // Inventory metrics.
                  if (narrow)
                    Column(
                      children: [
                        _MetricCard(
                          title: 'Total Products',
                          value: totalProducts.toString(),
                          icon: Icons.inventory_2_outlined,
                        ),
                        _MetricCard(
                          title: 'Low Stock',
                          value: lowStockProducts.toString(),
                          icon: Icons.warning_amber_outlined,
                          color: Colors.orange,
                        ),
                        _MetricCard(
                          title: 'Out of Stock',
                          value: outOfStockProducts.toString(),
                          icon: Icons.remove_shopping_cart_outlined,
                          color: Colors.red,
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: _MetricCard(
                            title: 'Total Products',
                            value: totalProducts.toString(),
                            icon: Icons.inventory_2_outlined,
                          ),
                        ),
                        Expanded(
                          child: _MetricCard(
                            title: 'Low Stock',
                            value: lowStockProducts.toString(),
                            icon: Icons.warning_amber_outlined,
                            color: Colors.orange,
                          ),
                        ),
                        Expanded(
                          child: _MetricCard(
                            title: 'Out of Stock',
                            value: outOfStockProducts.toString(),
                            icon: Icons.remove_shopping_cart_outlined,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 24),

                  // Inventory valuation.
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total Inventory Valuation',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),

                          const SizedBox(height: 20),

                          _ValuationRow(
                            title: 'At Purchase Price',
                            value: totalPurchaseValue,
                          ),

                          const SizedBox(height: 16),

                          _ValuationRow(
                            title: 'At Selling Price',
                            value: totalSellingValue,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Products section.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Products',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        '$totalProducts items',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  if (products.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text('No products available.'),
                        ),
                      ),
                    )
                  else
                    ...products.map(
                      (product) => _ProductCard(
                        product: product,
                      ),
                    ),

                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Inventory metric card.
class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: (color ?? theme.colorScheme.primary)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: color ?? theme.colorScheme.primary,
                size: 26,
              ),
            ),

            const SizedBox(width: 16),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inventory valuation row.
class _ValuationRow extends StatelessWidget {
  const _ValuationRow({
    required this.title,
    required this.value,
  });

  final String title;
  final double value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '\$${value.toStringAsFixed(2)}',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

/// Individual product card.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
  });

  final Product product;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(
          Icons.inventory_2_outlined,
        ),
        title: Text(product.name),
        subtitle: Text(
          'SKU: ${product.sku} • Stock: ${product.stockQuantity}',
        ),
        trailing: Text(
          product.stockQuantity > 0
              ? '\$${product.sellingPrice.toStringAsFixed(2)}'
              : 'Out of Stock',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: product.stockQuantity > 0
                ? theme.colorScheme.onSurface
                : theme.colorScheme.error,
          ),
        ),
      ),
    );
  }
}
