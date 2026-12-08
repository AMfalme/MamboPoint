import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../domain/product_filter.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

/// Inventory overview dashboard.
class InventoryDashboardPage extends ConsumerStatefulWidget {
  const InventoryDashboardPage({Key? key}) : super(key: key);
  @override
  ConsumerState<InventoryDashboardPage> createState() =>
      _InventoryDashboardPageState();
}

class _InventoryDashboardPageState extends ConsumerState<InventoryDashboardPage> {
  @override
  Widget build(BuildContext context) {
    final products =
        ref.watch(productListProvider).value?.products ?? const <Product>[];
    final totalProducts = products.length;
    final lowStockProducts =
        products.where((p) => p.stockStatus == StockStatus.lowStock).length;
    final outOfStockProducts =
        products.where((p) => p.stockStatus == StockStatus.outOfStock).length;
    final totalPurchaseValue =
        products.fold(0.0, (sum, p) => sum + p.purchasePrice * p.stockQuantity);
    final totalSellingValue =
        products.fold(0.0, (sum, p) => sum + p.sellingPrice * p.stockQuantity);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventory Dashboard'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Inventory Overview',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 24),
            // Key metrics cards
            Row(
              children: [
                _MetricCard(
                  title: 'Total Products',
                  value: totalProducts.toString(),
                  icon: Icons.inventory,
                ),
                _MetricCard(
                  title: 'Low Stock',
                  value: lowStockProducts.toString(),
                  icon: Icons.warning,
                  color: Colors.orange,
                ),
                _MetricCard(
                  title: 'Out of Stock',
                  value: outOfStockProducts.toString(),
                  icon: Icons.shopping_basket_outlined,
                  color: Colors.red,
                ),
              ],
              const SizedBox(height: 24),
              // Total valuation
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Inventory Valuation',
                        style:
                            TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'At Purchase Price',
                            style: TextStyle(fontSize: 16),
                          ),
                          Text(
                            '\$${totalPurchaseValue.toStringAsFixed(2)}',
                            style:
                                const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'At Selling Price',
                            style: TextStyle(fontSize: 16),
                          ),
                          Text(
                            '\$${totalSellingValue.toStringAsFixed(2)}',
                            style:
                                const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),
            // Products list
            const Text(
              'Products',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            ...products.map((product) => _ProductCard(product: product)),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color? color;
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    this.color,
  });
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Icon(icon, size: 32, color: color),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  const _ProductCard({required this.product});
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(product.name),
        subtitle: Text('SKU: ${product.sku} • Stock: ${product.stockQuantity}'),
        trailing: Text(
          '${product.stockQuantity > 0 ? '\$${product.sellingPrice.toStringAsFixed(2)}' : 'Out of Stock'}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        onTap: () {
          // Navigate to product details
        },
      ),
    );
  }
}
