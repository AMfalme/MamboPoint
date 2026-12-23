import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/auth_providers.dart';
import '../../features/auth/providers/session_providers.dart';
import '../../features/products/providers/product_list_provider.dart'
    show canManageProductsProvider;
import '../../features/sales/providers/sale_providers.dart';
import '../../models/user_role.dart';
import '../navigation/app_destination.dart';
import '../theme/app_colors.dart';
import 'mambo_logo.dart';

/// MamboPoint navigation sidebar.
///
/// Navigation, role checks and sign-out behavior are kept in this widget;
/// the styling follows the MamboPoint dashboard's deep-green / bright-green
/// brand palette.
class AppSidebar extends ConsumerStatefulWidget {
  const AppSidebar({
    super.key,
    this.current = AppDestination.products,
    this.collapsed = false,
    this.onToggleCollapsed,
    this.onSelect,
    this.onLogout,
  });

  final AppDestination current;
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;
  final ValueChanged<AppDestination>? onSelect;

  /// Called after a successful sign-out.
  final VoidCallback? onLogout;

  @override
  ConsumerState<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends ConsumerState<AppSidebar> {
  static const Color _green = Color(0xFF004D2B);
  static const Color _deepGreen = Color(0xFF003B22);
  static const Color _activeGreen = Color(0xFF18B51B);
  static const Color _softGreen = Color(0xFFB8F0C1);
  static const Color _orange = Color(0xFFFF9800);

  late final Set<String> _expandedGroups = <String>{
    if (_isInventoryDestination(widget.current)) 'Inventory',
    if (widget.current == AppDestination.purchases ||
        widget.current == AppDestination.purchaseHistory)
      'Purchases',
    if (widget.current == AppDestination.sales ||
        widget.current == AppDestination.customers)
      'Sales',
  };

  bool _isInventoryDestination(AppDestination destination) =>
      destination == AppDestination.products ||
      destination == AppDestination.inventory ||
      destination == AppDestination.stockOverview ||
      destination == AppDestination.categories ||
      destination == AppDestination.stockLevels ||
      destination == AppDestination.stockAdjustments;

  bool _isGroupActive(String group) {
    switch (group) {
      case 'Inventory':
        return _isInventoryDestination(widget.current);
      case 'Purchases':
        return widget.current == AppDestination.purchases ||
            widget.current == AppDestination.purchaseHistory;
      case 'Sales':
        return widget.current == AppDestination.sales ||
            widget.current == AppDestination.customers;
      default:
        return false;
    }
  }

  void _toggleGroup(String group) {
    setState(() {
      if (_expandedGroups.contains(group)) {
        if (!_isGroupActive(group)) _expandedGroups.remove(group);
      } else {
        _expandedGroups
          ..clear()
          ..add(group);
      }
    });
  }

  void _selectDestination(AppDestination destination) {
    widget.onSelect?.call(destination);
  }

  bool _canSee(AppDestination destination) {
    final UserRole? role = ref.read(currentUserRoleProvider);
    return switch (destination) {
      AppDestination.categories => ref.read(canManageProductsProvider),
      AppDestination.stockAdjustments => isStockAdjusterRole(role),
      AppDestination.userManagement =>
        role == UserRole.owner ||
            role == UserRole.admin ||
            role == UserRole.super_admin,
      _ => true,
    };
  }

  List<_SubmenuItem> _inventoryChildren() {
    final items = <_SubmenuItem>[
      _SubmenuItem(
        label: 'Products',
        icon: Icons.widgets_outlined,
        selected: widget.current == AppDestination.products,
        onTap: () => _selectDestination(AppDestination.products),
      ),
      _SubmenuItem(
        label: 'Stock Overview',
        icon: Icons.stacked_bar_chart_outlined,
        selected: widget.current == AppDestination.stockOverview,
        onTap: () => _selectDestination(AppDestination.stockOverview),
      ),
      _SubmenuItem(
        label: 'Categories',
        icon: Icons.category_outlined,
        selected: widget.current == AppDestination.categories,
        onTap: () => _selectDestination(AppDestination.categories),
      ),
      _SubmenuItem(
        label: 'Stock Levels',
        icon: Icons.inventory_outlined,
        selected: widget.current == AppDestination.stockLevels,
        onTap: () => _selectDestination(AppDestination.stockLevels),
      ),
      _SubmenuItem(
        label: 'Stock Adjustments',
        icon: Icons.tune_outlined,
        selected: widget.current == AppDestination.stockAdjustments,
        onTap: () => _selectDestination(AppDestination.stockAdjustments),
      ),
    ];

    const byLabel = <String, AppDestination>{
      'Categories': AppDestination.categories,
      'Stock Levels': AppDestination.stockLevels,
      'Stock Adjustments': AppDestination.stockAdjustments,
    };

    return items
        .where((item) =>
            byLabel[item.label] == null || _canSee(byLabel[item.label]!))
        .toList(growable: false);
  }

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
      widget.onLogout?.call();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to sign out. Please try again.'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _showPlaceholder(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label is coming soon.'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.collapsed
          ? AppBreakpoints.sidebarRailWidthCollapsed
          : AppBreakpoints.sidebarWidth,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_green, _deepGreen],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x26001F12),
            blurRadius: 12,
            offset: Offset(3, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildBrand(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              children: [
                _buildSingleItem(
                  label: 'Dashboard',
                  icon: Icons.dashboard_rounded,
                  selected: widget.current == AppDestination.dashboard,
                  onTap: () => _selectDestination(AppDestination.dashboard),
                ),
                const SizedBox(height: AppSpacing.xs),
                _buildGroup(
                  label: 'Inventory',
                  icon: Icons.inventory_2_outlined,
                  defaultDestination: AppDestination.stockOverview,
                  children: _inventoryChildren(),
                ),
                _buildGroup(
                  label: 'Purchases',
                  icon: Icons.shopping_cart_outlined,
                  defaultDestination: AppDestination.purchaseHistory,
                  children: [
                    _SubmenuItem(
                      label: 'Add Purchase',
                      icon: Icons.add_shopping_cart_outlined,
                      selected: widget.current == AppDestination.purchases,
                      onTap: () =>
                          _selectDestination(AppDestination.purchases),
                    ),
                    _SubmenuItem(
                      label: 'Purchase History',
                      icon: Icons.history_rounded,
                      selected:
                          widget.current == AppDestination.purchaseHistory,
                      onTap: () => _selectDestination(
                        AppDestination.purchaseHistory,
                      ),
                    ),
                    _SubmenuItem(
                      label: 'Suppliers',
                      icon: Icons.local_shipping_outlined,
                      onTap: () => _showPlaceholder('Suppliers'),
                    ),
                    _SubmenuItem(
                      label: 'Purchase Returns',
                      icon: Icons.assignment_return_outlined,
                      onTap: () => _showPlaceholder('Purchase Returns'),
                    ),
                  ],
                ),
                _buildGroup(
                  label: 'Sales',
                  icon: Icons.trending_up_rounded,
                  defaultDestination: AppDestination.products,
                  children: [
                    _SubmenuItem(
                      label: 'New Sale',
                      icon: Icons.point_of_sale_outlined,
                      onTap: () =>
                          _selectDestination(AppDestination.products),
                    ),
                    _SubmenuItem(
                      label: 'Sales History',
                      icon: Icons.history_rounded,
                      selected: widget.current == AppDestination.sales,
                      onTap: () => _selectDestination(AppDestination.sales),
                    ),
                    _SubmenuItem(
                      label: 'Customers',
                      icon: Icons.people_outline_rounded,
                      selected: widget.current == AppDestination.customers,
                      onTap: () =>
                          _selectDestination(AppDestination.customers),
                    ),
                    _SubmenuItem(
                      label: 'Sales Returns',
                      icon: Icons.assignment_return_outlined,
                      onTap: () => _showPlaceholder('Sales Returns'),
                    ),
                  ],
                ),
                _buildSingleItem(
                  label: 'Reports',
                  icon: Icons.bar_chart_rounded,
                  selected: widget.current == AppDestination.reports,
                  onTap: () => _selectDestination(AppDestination.reports),
                ),
                _buildSingleItem(
                  label: 'Documents',
                  icon: Icons.description_outlined,
                  onTap: () => _showPlaceholder('Documents'),
                ),
                _buildSingleItem(
                  label: 'User Management',
                  icon: Icons.people_alt_outlined,
                  selected: widget.current == AppDestination.userManagement,
                  onTap: () =>
                      _selectDestination(AppDestination.userManagement),
                ),
                _buildSingleItem(
                  label: 'Store Management',
                  icon: Icons.storefront_outlined,
                  onTap: () => _showPlaceholder('Store Management'),
                ),
              ],
            ),
          ),
          _buildBottomActions(),
          if (!widget.collapsed) _buildGrowthFooter(),
          if (widget.onToggleCollapsed != null) _buildCollapseControl(),
        ],
      ),
    );
  }

  Widget _buildBrand() {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.collapsed ? AppSpacing.xs : AppSpacing.sm,
        AppSpacing.sm,
        widget.collapsed ? AppSpacing.xs : AppSpacing.sm,
        AppSpacing.md,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 104),
        padding: EdgeInsets.all(widget.collapsed ? 8 : 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: widget.collapsed
              ? const MamboLogo(markSize: 38, showWordmark: false)
              : const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MamboLogo(markSize: 48),
                ),
        ),
      ),
    );
  }

  Widget _buildSingleItem({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    bool selected = false,
    Widget? trailing,
    VoidCallback? onTrailingTap,
  }) {
    final Color foreground =
        selected ? Colors.white : Colors.white.withValues(alpha: 0.94);

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Tooltip(
        message: widget.collapsed ? label : '',
        child: Material(
          color: selected ? _activeGreen : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(13),
            hoverColor: Colors.white.withValues(alpha: 0.09),
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.collapsed ? 0 : 14,
                ),
                child: Row(
                  mainAxisAlignment: widget.collapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Icon(icon, size: 22, color: foreground),
                    if (!widget.collapsed) ...[
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 14,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (trailing != null)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onTrailingTap,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: trailing,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroup({
    required String label,
    required IconData icon,
    required List<_SubmenuItem> children,
    required AppDestination defaultDestination,
  }) {
    final expanded = _expandedGroups.contains(label);
    final active = _isGroupActive(label);

    return Column(
      children: [
        _buildSingleItem(
          label: label,
          icon: icon,
          selected: active && !widget.collapsed,
          onTap: () {
            _selectDestination(defaultDestination);
            setState(() {
              _expandedGroups
                ..clear()
                ..add(label);
            });
          },
          trailing: Icon(
            expanded
                ? Icons.keyboard_arrow_down_rounded
                : Icons.chevron_right_rounded,
            size: 22,
            color: Colors.white.withValues(alpha: 0.9),
          ),
          onTrailingTap: () => _toggleGroup(label),
        ),
        if (expanded && !widget.collapsed)
          ...children.map(_buildSubmenuItem),
      ],
    );
  }

  Widget _buildSubmenuItem(_SubmenuItem item) {
    final foreground =
        item.selected ? Colors.white : _softGreen.withValues(alpha: 0.95);

    return Padding(
      padding: const EdgeInsets.only(left: 24, bottom: 4),
      child: Tooltip(
        message: widget.collapsed ? item.label : '',
        child: Material(
          color: item.selected
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: item.onTap,
            borderRadius: BorderRadius.circular(9),
            hoverColor: Colors.white.withValues(alpha: 0.08),
            child: SizedBox(
              height: 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Icon(item.icon, size: 17, color: foreground),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 12.5,
                          fontWeight: item.selected
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (item.selected)
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: _activeGreen,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        6,
        AppSpacing.md,
        6,
      ),
      child: Column(
        children: [
          Container(
            height: 1,
            margin: const EdgeInsets.only(bottom: 10),
            color: Colors.white.withValues(alpha: 0.28),
          ),
          _buildSingleItem(
            label: 'Settings',
            icon: Icons.settings_outlined,
            selected: widget.current == AppDestination.settings,
            onTap: () => _selectDestination(AppDestination.settings),
          ),
          _buildSingleItem(
            label: 'Logout',
            icon: Icons.logout_rounded,
            onTap: _signOut,
          ),
        ],
      ),
    );
  }

  Widget _buildGrowthFooter() {
    return Container(
      height: 132,
      margin: const EdgeInsets.only(top: 2),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFF006B31), Color(0xFF003C23)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: -24,
            right: -22,
            bottom: -42,
            child: Transform.rotate(
              angle: -0.16,
              child: Container(
                height: 72,
                decoration: BoxDecoration(
                  color: _activeGreen.withValues(alpha: 0.36),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
          ),
          Positioned(
            left: -30,
            right: -30,
            bottom: -58,
            child: Transform.rotate(
              angle: -0.16,
              child: Container(
                height: 78,
                decoration: BoxDecoration(
                  color: const Color(0xFF008A3B).withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
          ),
          if (!widget.collapsed)
            const Positioned(
              left: 22,
              top: 17,
              child: Text(
                'Grow Your\nBusiness!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  height: 1.08,
                  fontWeight: FontWeight.w600,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          Positioned(
            left: 25,
            bottom: 19,
            child: Container(
              width: 94,
              height: 3,
              decoration: BoxDecoration(
                color: _orange,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollapseControl() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Tooltip(
        message: widget.collapsed ? 'Expand menu' : 'Minimise menu',
        child: Material(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: widget.onToggleCollapsed,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 42,
              child: Row(
                mainAxisAlignment: widget.collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  if (!widget.collapsed)
                    const SizedBox(width: AppSpacing.md),
                  Icon(
                    widget.collapsed
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                    size: 21,
                    color: Colors.white,
                  ),
                  if (!widget.collapsed) ...[
                    const SizedBox(width: AppSpacing.md),
                    const Text(
                      'Minimise',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SubmenuItem {
  const _SubmenuItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
}