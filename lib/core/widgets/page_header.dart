import 'package:flutter/material.dart';

/// Global page header widget for product management screens.
/// Follows the POS reference layout with MamboPoint branding, title, and optional Add Product CTA.
class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.showAddProduct,
    required this.onAddProduct,
    Key? key,
  }) : super(key: key);

  final String title;
  final bool showAddProduct;
  final VoidCallback? onAddProduct;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool narrow =
            constraints.maxWidth < 600; // Header stacks on phones

        final Widget titleWidget = Text(
          title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            height: 1.2,
          ),
        );

        final Widget subtitleWidget = Text(
          'Manage your inventory and product information',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.35,
          ),
        );

        final Widget addButton = FilledButton.icon(
          onPressed: onAddProduct,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add Product'),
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
          children: <Widget>[
            const Align(
              alignment: Alignment.centerLeft,
              child: MamboLogo(markSize: 36),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(child: titleWidget),
                if (narrow) ...<Widget>[
                  const SizedBox(height: 8),
                  if (showAddProduct) addButton,
                ],
                if (!narrow) ...<Widget>[addButton],
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Public wrapper widget for the page header.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.showAddProduct = true,
    required this.onAddProduct,
    Key? key,
  }) : super(key: key);

  final String title;
  final bool showAddProduct;
  final VoidCallback? onAddProduct;

  @override
  Widget build(BuildContext context) {
    return _PageHeader(
      title: title,
      showAddProduct: showAddProduct,
      onAddProduct: onAddProduct,
    );
  }
}