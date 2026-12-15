import 'package:flutter/material.dart';

import '../../../../models/product.dart';

/// Shared product thumbnail widget
class ProductThumbnail extends StatelessWidget {
  const ProductThumbnail({
    super.key,
    required this.product,
    this.size = 40,
    this.borderRadius,
  });

  final Product product;
  final double size;
  final BorderRadiusGeometry? borderRadius;

  @override
  Widget build(BuildContext context) {
    final imageUrl = product.imageUrl;
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        borderRadius: borderRadius ?? BorderRadius.circular(4),
      ),
      child: hasImage
          ? Image.network(
              imageUrl,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _buildPlaceholder(context),
            )
          : _buildPlaceholder(context),
    );
  }

  Widget _buildPlaceholder(BuildContext context) => Center(
    child: Icon(
      Icons.shopping_basket_outlined,
      // The storefront passes `double.infinity` to fill its card; an icon
      // cannot take an infinite size, so fall back to a sane default.
      size: size.isFinite ? size * 0.6 : 48,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
