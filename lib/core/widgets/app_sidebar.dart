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

  /// Called after a successful sign-out. `MyApp` uses it to return to the
  /// public Shop; when null the auth-state listener there does the same.
  final VoidCallback? onLogout;

  @override
  ConsumerState<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends ConsumerState<AppSidebar> {
  late final Set<String> _expandedGroups = <String>{
    if (widget.current == AppDestination.products ||
        widget.current == AppDestination.inventory ||
        widget.current == AppDestination.stockOverview ||
        widget.current == AppDestination.categories ||
        widget.current == AppDestination.stockLevels ||
        widget.current == AppDestination.stockAdjustments)
      'Inventory',
    if (widget.current == AppDestination.purchases ||
        widget.current == AppDestination.purchaseHistory)
      'Purchases',
    if (widget.current == AppDestination.sales ||
        widget.current == AppDestination.customers)
      'Sales',
  };

  bool _isGroupActive(String group) {
    switch (group) {
      case 'Inventory':
        return widget.current == AppDestination.inventory ||
            widget.current == AppDestination.products ||
            widget.current == AppDestination.stockOverview ||
            widget.current == AppDestination.categories ||
            widget.current == AppDestination.stockLevels ||
            widget.current == AppDestination.stockAdjustments;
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
    final bool isActive = _isGroupActive(group);
    setState(() {
      if (_expandedGroups.contains(group)) {
        if (!isActive) {
          _expandedGroups.remove(group);
        }
      } else {
        _expandedGroups.clear();
        _expandedGroups.add(group);
      }
    });
  }

  List<_SubmenuItem> _inventoryChildren() {
    final List<_SubmenuItem> all = <_SubmenuItem>[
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
    const Map<String, AppDestination> byLabel = <String, AppDestination>{
      'Categories': AppDestination.categories,
      'Stock Levels': AppDestination.stockLevels,
      'Stock Adjustments': AppDestination.stockAdjustments,
    };
    return all
        .where(
          (_SubmenuItem item) =>
              byLabel[item.label] == null || _canSee(byLabel[item.label]!),
        )
        .toList(growable: false);
  }

  Widget buildUserManagementItem() {
    // Visible to managers AND to signed-in users without a role yet:
    // the latter reach the "Invitations for me" acceptance section.
    // (Write actions on the page itself stay manager-gated, and the
    // rules enforce everything server-side regardless.)
    return _buildSingleItem(
      label: 'User Management',
      icon: Icons.person_outline_rounded,
      selected: widget.current == AppDestination.userManagement,
      onTap: () => _selectDestination(AppDestination.userManagement),
    );
  }

  void _selectDestination(AppDestination destination) {
    widget.onSelect?.call(destination);
  }

  /// Role-based visibility (UX only — providers, repositories and
  /// Firestore rules enforce the same checks server-side):
  /// categories need product managers; stock adjustments need stock
  /// adjusters; user management needs owners/admins; stock levels are
  /// readable by every business member.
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

  /// Signs the current user out via the existing [AuthRepository].
  ///
  /// `MyApp` listens to the auth state and returns to the public Shop at
  /// `/`, so no navigation happens here beyond the optional [AppSidebar.onLogout]
  /// notification.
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
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Container(
      width: widget.collapsed
          ? AppBreakpoints.sidebarRailWidthCollapsed
          : AppBreakpoints.sidebarWidth,
      decoration: BoxDecoration(
        color: const Color(0xFFF0EFFB),
        border: Border(
          right: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildBrand(),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              children: [
                _buildSingleItem(
                  label: 'Dashboard',
                  icon: Icons.dashboard_outlined,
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
                      onTap: () => _selectDestination(AppDestination.purchases),
                    ),
                    _SubmenuItem(
                      label: 'Purchase History',
                      icon: Icons.history_rounded,
                      selected:
                          widget.current == AppDestination.purchaseHistory,
                      onTap: () =>
                          _selectDestination(AppDestination.purchaseHistory),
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
                      onTap: () => _selectDestination(AppDestination.products),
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
                      onTap: () => _selectDestination(AppDestination.customers),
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
                  icon: Icons.analytics_outlined,
                  selected: widget.current == AppDestination.reports,
                  onTap: () => _selectDestination(AppDestination.reports),
                ),

                _buildSingleItem(
                  label: 'Documents',
                  icon: Icons.description_outlined,
                  onTap: () => _showPlaceholder('Documents'),
                ),

                buildUserManagementItem(),

                _buildSingleItem(
                  label: 'Store Management',
                  icon: Icons.store_outlined,
                  onTap: () => _showPlaceholder('Store Management'),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: Color(0xFFDCD9ED)),

          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              children: [
                _buildSingleItem(
                  label: 'Settings',
                  icon: Icons.settings_outlined,
                  selected: widget.current == AppDestination.settings,
                  onTap: () => _selectDestination(AppDestination.settings),
                ),
                _buildSingleItem(
                  label: 'Logout',
                  icon: Icons.logout_rounded,
                  foreground: const Color(0xFFB42318),
                  onTap: _signOut,
                ),
              ],
            ),
          ),

          if (widget.onToggleCollapsed != null) _buildCollapseControl(),
        ],
      ),
    );
  }

  Widget _buildBrand() {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.collapsed ? AppSpacing.xs : AppSpacing.md,
        AppSpacing.xl,
        widget.collapsed ? AppSpacing.xs : AppSpacing.md,
        AppSpacing.xl,
      ),
      child: widget.collapsed
          ? const Center(child: MamboLogo(markSize: 36, showWordmark: false))
          : const Align(
              alignment: Alignment.centerLeft,
              child: MamboLogo(markSize: 36),
            ),
    );
  }

  Widget _buildSingleItem({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    bool selected = false,
    Color? foreground,
    Widget? trailing,
    VoidCallback? onTrailingTap,
  }) {
    final Color color =
        foreground ?? (selected ? Colors.white : const Color(0xFF20202A));

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Tooltip(
        message: widget.collapsed ? label : '',
        child: Material(
          color: selected ? const Color(0xFF3735F5) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              height: 46,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.collapsed ? 0 : AppSpacing.md,
                ),
                child: Row(
                  mainAxisAlignment: widget.collapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Icon(icon, size: 21, color: color),
                    if (!widget.collapsed) ...[
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 14,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    if (!widget.collapsed && trailing != null) ...[
                      const SizedBox(width: AppSpacing.md),
                      GestureDetector(
                        onTap: onTrailingTap,
                        child: trailing,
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
    final bool expanded = _expandedGroups.contains(label);
    final bool isActive = _isGroupActive(label);
    final Color color = isActive ? Colors.white : const Color(0xFF20202A);

    return Column(
      children: [
        _buildSingleItem(
          label: label,
          icon: icon,
          selected: isActive && !widget.collapsed,
          onTap: () {
            _selectDestination(defaultDestination);
            setState(() {
              _expandedGroups.clear();
              _expandedGroups.add(label);
            });
          },
          trailing: Icon(
            expanded ? Icons.arrow_drop_down_rounded : Icons.chevron_right_rounded,
            size: 21,
            color: color,
          ),
          onTrailingTap: () => _toggleGroup(label),
        ),
        if (expanded) ...children.map(_buildSubmenuItem),
      ],
    );
  }

  Widget _buildSubmenuItem(_SubmenuItem item) {
    final Color foreground = item.selected
        ? const Color(0xFF3735F5)
        : const Color(0xFF555565);

    return Padding(
      padding: EdgeInsets.only(
        left: widget.collapsed ? 0 : AppSpacing.lg,
        bottom: AppSpacing.xs,
      ),
      child: Tooltip(
        message: widget.collapsed ? item.label : '',
        child: Material(
          color: item.selected ? const Color(0xFFDEDEFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: item.onTap,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 38,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.collapsed ? 0 : AppSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: widget.collapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    Icon(item.icon, size: 17, color: foreground),
                    if (!widget.collapsed) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 12.5,
                            fontWeight: item.selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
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

  Widget _buildCollapseControl() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Tooltip(
        message: widget.collapsed ? 'Expand menu' : 'Minimise menu',
        child: Material(
          color: const Color(0xFFE6E5F3),
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: widget.onToggleCollapsed,
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              height: 42,
              child: Row(
                mainAxisAlignment: widget.collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  if (!widget.collapsed) const SizedBox(width: AppSpacing.md),
                  Icon(
                    widget.collapsed
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                    size: 21,
                    color: const Color(0xFF555565),
                  ),
                  if (!widget.collapsed) ...[
                    const SizedBox(width: AppSpacing.md),
                    const Text(
                      'Minimise',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF555565),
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
