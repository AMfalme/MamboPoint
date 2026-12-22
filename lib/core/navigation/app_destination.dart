import 'package:flutter/material.dart';

/// The navigation destinations of MamboPoint POS.
///
/// Inventory is an expandable parent destination containing:
/// - Products
/// - Stock Overview
/// - Stock Movements
/// - Stock Adjustments
/// - Low Stock
///
/// Products and the other inventory pages remain independent destinations
/// so AppShell can identify and highlight the currently active page.
enum AppDestination {
  dashboard(label: 'Dashboard', icon: Icons.dashboard_outlined),

  // Inventory parent and its child destinations.
  inventory(label: 'Inventory', icon: Icons.inventory_outlined),
  products(label: 'Products', icon: Icons.widgets_outlined),
  stockOverview(label: 'Stock Overview', icon: Icons.warehouse_outlined),
  categories(label: 'Categories', icon: Icons.category_outlined),
  stockLevels(label: 'Stock Levels', icon: Icons.inventory_outlined),
  stockMovements(label: 'Stock Movements', icon: Icons.swap_horiz_rounded),
  stockAdjustments(label: 'Stock Adjustments', icon: Icons.tune_rounded),
  lowStock(label: 'Low Stock', icon: Icons.warning_amber_outlined),

  customers(label: 'Customers', icon: Icons.people_outline_rounded),
  shop(label: 'Shop', icon: Icons.shop_outlined, requiresAuthentication: false),
  loginAndSignup(
    label: 'Login',
    icon: Icons.login_outlined,
    requiresAuthentication: false,
  ),
  purchases(label: 'Purchases', icon: Icons.shopping_cart_outlined),
  purchaseHistory(label: 'Purchase History', icon: Icons.history_rounded),
  suppliers(label: 'Suppliers', icon: Icons.local_shipping_outlined),
  sales(label: 'Sales', icon: Icons.show_chart_rounded),
  reports(label: 'Reports', icon: Icons.analytics_outlined),
  settings(label: 'Settings', icon: Icons.settings_outlined),
  userManagement(label: 'User Management', icon: Icons.person_outline_rounded);

  const AppDestination({
    required this.label,
    required this.icon,
    this.requiresAuthentication = true,
  });

  /// Text shown in the sidebar and in tooltips when collapsed.
  final String label;

  /// Icon displayed alongside the destination label.
  final IconData icon;

  /// Whether this destination may only be shown to signed-in users.
  ///
  /// The public Shop is the landing page (`/`), so it is the one
  /// destination that must stay reachable without authentication.
  /// Every other destination is a private business page and is guarded
  /// by `AuthGate` / `MyApp` before it is rendered.
  final bool requiresAuthentication;

  /// Whether this destination is an expandable navigation group.
  bool get isGroup => children.isNotEmpty;

  /// Whether this destination belongs to a navigation group.
  bool get isChild => parent != null;

  /// Parent navigation destination.
  ///
  /// Returns null for top-level destinations.
  AppDestination? get parent {
    switch (this) {
      case products:
      case stockOverview:
      case categories:
      case stockLevels:
      case stockMovements:
      case stockAdjustments:
      case lowStock:
        return AppDestination.inventory;

      default:
        return null;
    }
  }

  /// Child destinations belonging to this navigation group.
  ///
  /// Non-group destinations return an empty list.
  List<AppDestination> get children {
    switch (this) {
      case inventory:
        return const [
          AppDestination.products,
          AppDestination.stockOverview,
          AppDestination.categories,
          AppDestination.stockLevels,
          AppDestination.stockMovements,
          AppDestination.stockAdjustments,
          AppDestination.lowStock,
        ];

      default:
        return const [];
    }
  }

  /// Determines whether this destination belongs to the same
  /// navigation group as another destination.
  bool contains(AppDestination destination) {
    return children.contains(destination);
  }

  /// Determines whether this destination or one of its children
  /// should cause the parent navigation group to appear active.
  bool isActiveFor(AppDestination currentDestination) {
    return this == currentDestination || children.contains(currentDestination);
  }
}
