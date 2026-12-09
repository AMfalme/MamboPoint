
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/app_shell.dart';
import '../../../core/navigation/app_destination.dart';
import '../../../models/product.dart';

/// Screen showing detailed product information.
///
/// Uses the shared AppShell for global application navigation,
/// branding, sidebar and top navigation.
class ProductDetailsPage extends ConsumerStatefulWidget {
  const ProductDetailsPage({
    required this.product,
    this.onEditProduct,
    this.onAddToTransaction,
    this.onSelectDestination,
    super.key,
  });

  final Product product;

  /// Callback for opening the Edit Product page.
  final VoidCallback? onEditProduct;

  /// Callback for adding this product to a transaction.
  final VoidCallback? onAddToTransaction;

  /// Callback for global sidebar navigation.
  final ValueChanged<AppDestination>? onSelectDestination;

  @override
  ConsumerState<ProductDetailsPage> createState() =>
      _ProductDetailsPageState();
}

class _ProductDetailsPageState
    extends ConsumerState<ProductDetailsPage> {

  Product get product => widget.product;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentDestination: AppDestination.products,
      onDestinationSelected: widget.onSelectDestination,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPageHeader(context),

                const SizedBox(height: 24),

                _buildProductOverview(context),

                const SizedBox(height: 20),

                _buildProductInformation(context),

                const SizedBox(height: 20),

                _buildPricingInformation(context),

                const SizedBox(height: 20),

                _buildStockInformation(context),

                const SizedBox(height: 24),

                _buildActions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PAGE HEADER
  // ---------------------------------------------------------------------------

  Widget _buildPageHeader(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Product Details',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'View product information, pricing and stock availability.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text('Back'),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PRODUCT OVERVIEW
  // ---------------------------------------------------------------------------

  Widget _buildProductOverview(BuildContext context) {
    final theme = Theme.of(context);

    return _buildSectionCard(
      context,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 550;

          final image = ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: product.imageUrl != null &&
                    product.imageUrl!.isNotEmpty
                ? Image.network(
                    product.imageUrl!,
                    width: isWide ? 220 : double.infinity,
                    height: 200,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return _buildImagePlaceholder(
                        context,
                        isWide ? 220 : double.infinity,
                      );
                    },
                  )
                : _buildImagePlaceholder(
                    context,
                    isWide ? 220 : double.infinity,
                  ),
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'SKU: ${product.sku}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 12),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildStatusBadge(
                    context,
                    product.isActive ? 'Active' : 'Inactive',
                    product.isActive,
                  ),
                  _buildStockBadge(context),
                ],
              ),

              const SizedBox(height: 16),

              Text(
                product.description?.isNotEmpty == true
                    ? product.description!
                    : 'No product description available.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          );

          if (!isWide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                image,
                const SizedBox(height: 20),
                details,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              image,
              const SizedBox(width: 24),
              Expanded(child: details),
            ],
          );
        },
      ),
    );
  }

  Widget _buildImagePlaceholder(
    BuildContext context,
    double width,
  ) {
    return Container(
      width: width,
      height: 200,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.image_outlined, size: 48),
          SizedBox(height: 8),
          Text('No product image'),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PRODUCT INFORMATION
  // ---------------------------------------------------------------------------

  Widget _buildProductInformation(BuildContext context) {
    return _buildSectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            context,
            'Product Information',
            Icons.inventory_2_outlined,
          ),

          const SizedBox(height: 16),

          _buildInfoRow(context, 'Product Name', product.name),
          _buildInfoRow(context, 'SKU', product.sku),
          _buildInfoRow(
            context,
            'Barcode',
            product.barcode?.isNotEmpty == true
                ? product.barcode!
                : 'Not provided',
          ),
          _buildInfoRow(
            context,
            'Category',
            product.categoryLabel,
          ),
          _buildInfoRow(
            context,
            'Description',
            product.description?.isNotEmpty == true
                ? product.description!
                : 'No description',
          ),
          _buildInfoRow(context, 'Unit', product.unit),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PRICING INFORMATION
  // ---------------------------------------------------------------------------

  Widget _buildPricingInformation(BuildContext context) {
    return _buildSectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            context,
            'Pricing Information',
            Icons.payments_outlined,
          ),

          const SizedBox(height: 16),

          _buildInfoRow(
            context,
            'Purchase Price',
            _formatPrice(product.purchasePrice),
          ),

          _buildInfoRow(
            context,
            'Selling Price',
            _formatPrice(product.sellingPrice),
          ),

          _buildInfoRow(
            context,
            'Estimated Profit',
            _formatPrice(product.estimatedMargin),
          ),

          _buildInfoRow(
            context,
            'Profit Margin',
            product.marginPercentage != null
                ? '${product.marginPercentage!.toStringAsFixed(1)}%'
                : 'N/A',
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // STOCK INFORMATION
  // ---------------------------------------------------------------------------

  Widget _buildStockInformation(BuildContext context) {
    return _buildSectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            context,
            'Stock Information',
            Icons.warehouse_outlined,
          ),

          const SizedBox(height: 16),

          _buildInfoRow(
            context,
            'Current Stock',
            '${product.stockQuantity}',
          ),

          _buildInfoRow(
            context,
            'Stock Status',
            product.stockStatus.label,
          ),

          _buildInfoRow(
            context,
            'Low Stock Threshold',
            '${product.lowStockThreshold}',
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ACTIONS
  // ---------------------------------------------------------------------------

  Widget _buildActions(BuildContext context) {
    return _buildSectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle(
            context,
            'Actions',
            Icons.settings_outlined,
          ),

          const SizedBox(height: 16),

          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (widget.onEditProduct != null)
                FilledButton.icon(
                  onPressed: widget.onEditProduct,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit Product'),
                ),

              if (widget.onAddToTransaction != null)
                OutlinedButton.icon(
                  onPressed: widget.onAddToTransaction,
                  icon: const Icon(Icons.add_shopping_cart_outlined),
                  label: const Text('Add to Transaction'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // REUSABLE COMPONENTS
  // ---------------------------------------------------------------------------

  Widget _buildSectionCard(
    BuildContext context, {
    required Widget child,
  }) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    );
  }

  Widget _buildSectionTitle(
    BuildContext context,
    String title,
    IconData icon,
  ) {
    return Row(
      children: [
        Icon(
          icon,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(
    BuildContext context,
    String label,
    bool isActive,
  ) {
    final color = isActive ? Colors.green : Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildStockBadge(BuildContext context) {
    final status = product.stockStatus;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: Theme.of(context)
              .colorScheme
              .onSecondaryContainer,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  String _formatPrice(double amount) {
    return '\$${amount.toStringAsFixed(2)}';
  }
}
