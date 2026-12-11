import 'package:flutter/material.dart';

import '../../../../models/product.dart';

/// Shared product active/inactive badge
class SharedProductActiveBadge extends StatelessWidget {
  const SharedProductActiveBadge({
    super.key,
    required this.isActive,
    this.dense = false,
  });

  final bool isActive;
  final bool dense;

  @override
  Widget build(BuildContext context) {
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
        isActive ? 'Active' : 'Inactive',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      );
    );
  }
}

/// Shared stock status badge
class SharedStockStatusBadge extends StatelessWidget {
  const SharedStockStatusBadge({
    super.key,
    required this.status,
    this.dense = false,
  });

  final StockStatus status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return switch (status) {
      StockStatus.inStock => StatusBadge(
        label: 'In Stock',
        foreground: colorScheme.onPrimary,
        background: colorScheme.primary,
        icon: Icons.inventory_2_outlined,
        dense: dense,
      ),
      StockStatus.lowStock => StatusBadge(
        label: 'Low Stock',
        foreground: colorScheme.onSecondary,
        background: colorScheme.secondary,
        icon: Icons.warning_amber_outlined,
        dense: dense,
      ),
      StockStatus.outOfStock => StatusBadge(
        label: 'Out of Stock',
        foreground: colorScheme.onError,
        background: colorScheme.error,
        icon: Icons.remove_shopping_cart_outlined,
        dense: dense,
      ),
    };
  }
}

/// Shared status badge widget
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    required this.icon,
    this.dense = false,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData icon;
  final bool dense;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 6,
    ),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: foreground),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: foreground,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}
