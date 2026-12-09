import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/cloudinary_config.dart';
import '../../../core/providers/cloudinary_provider.dart';
import '../../../core/services/cloudinary_service.dart';
import '../../../core/widgets/cloudinary_image.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../domain/product_filter.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

/// Screen showing detailed product information.
class ProductDetailsPage extends ConsumerStatefulWidget {
  const ProductDetailsPage({
    required this.product,
    Key? key,
  }) : super(key: key);

  final Product product;
  @override
  ConsumerState<ProductDetailsPage> createState() => _ProductDetailsPageState();
}

class _ProductDetailsPageState extends ConsumerState<ProductDetailsPage> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product.name),
        actions: [
          // Edit button would go here in full implementation
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Product image
            widget.product.imageUrl != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      widget.product.imageUrl!,
                      height: 200,
                      fit: BoxFit.cover,
                    ),
                  )
                : const SizedBox(height: 20),
            const Text('No image'),
            const SizedBox(height: 24),
            // Product info
            _buildInfoRow(context, 'SKU', widget.product.sku),
            _buildInfoRow(context, 'Category', widget.product.categoryLabel),
            _buildInfoRow(context, 'Description', widget.product.description ?? ''),
            _buildInfoRow(context, 'Unit', widget.product.unit),
            _buildInfoRow(context, 'Purchase Price', '\$${widget.product.purchasePrice.toStringAsFixed(2)}'),
            _buildInfoRow(context, 'Selling Price', '\$${widget.product.sellingPrice.toStringAsFixed(2)}'),
            _buildInfoRow(context, 'Profit', '\$${widget.product.estimatedMargin.toStringAsFixed(2)}'),
            _buildInfoRow(context, 'Margin %', widget.product.marginPercentage != null
                ? '${widget.product.marginPercentage!.toStringAsFixed(1)}%'
                : 'N/A'),
            _buildInfoRow(context, 'Stock', '${widget.product.stockQuantity}'),
            _buildInfoRow(context, 'Stock Status', widget.product.stockStatus.label),
            _buildInfoRow(context, 'Low Stock Threshold', '${widget.product.lowStockThreshold}'),
            const SizedBox(height: 24),
            // Action buttons
            const Text('Actions', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {},
              child: const Text('Edit Product'),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {},
              child: const Text('Add to Transaction'),
            ),
          ],
        ),
      ),
    );
  }

  Drawer _buildDrawer(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor,
            ),
            child: const Text(
              'MamboPoint',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Dashboard'),
            onTap: () {
              // Navigate to dashboard
            },
          ),
          ListTile(
            leading: const Icon(Icons.inventory),
            title: const Text('Products'),
            onTap: () {
              // Navigate to products
            },
          ),
          ListTile(
            leading: const Icon(Icons.category),
            title: const Text('Categories'),
            onTap: () {
              // Navigate to categories
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Profile'),
            onTap: () {
              // Navigate to profile
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () {
              // Handle logout
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
            ),
          ),
          Expanded(
            flex: 5,
            child: Text(
              value,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}
