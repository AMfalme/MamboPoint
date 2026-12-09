import 'package:flutter/material.dart';

/// Reusable page header for MamboPoint management screens.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle = 'Manage your inventory and product information',
    this.showAddProduct = true,
    this.onAddProduct,
    this.actionLabel = 'Add Product',
    this.actionIcon = Icons.add,
  });

  final String title;
  final String subtitle;
  final bool showAddProduct;
  final VoidCallback? onAddProduct;
  final String actionLabel;
  final IconData actionIcon;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 600;

        final titleWidget = Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                height: 1.2,
              ),
        );

        final subtitleWidget = Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
        );

        final actionButton = FilledButton.icon(
          onPressed: onAddProduct,
          icon: Icon(actionIcon, size: 18),
          label: Text(actionLabel),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 12,
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            titleWidget,
            const SizedBox(height: 4),
            subtitleWidget,
            const SizedBox(height: 16),
            if (showAddProduct)
              Align(
                alignment: Alignment.centerRight,
                child: actionButton,
              ),
          ],
        );
      },
    );
  }
}