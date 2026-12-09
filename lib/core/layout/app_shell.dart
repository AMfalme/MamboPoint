
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../navigation/app_destination.dart';
import '../theme/app_colors.dart';
import '../widgets/app_sidebar.dart';
import 'app_top_bar.dart';

/// Shared application layout providing:
/// - Persistent application branding and top navigation.
/// - Responsive application sidebar.
/// - Expandable Inventory and other sidebar groups.
/// - Centralized sidebar collapse state.
/// - Active destination management.
/// - A flexible page content area.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.child,
    this.currentDestination = AppDestination.products,
    this.onDestinationSelected,
    this.onToggleSidebar,
  });

  final Widget child;
  final AppDestination currentDestination;
  final ValueChanged<AppDestination>? onDestinationSelected;
  final VoidCallback? onToggleSidebar;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late bool _isSidebarCollapsed;
  bool _wasNarrowLayout = false;
  bool _hasInitializedLayout = false;

  bool get _isNarrowLayout {
    return MediaQuery.sizeOf(context).width <
        AppBreakpoints.sidebarRailWidth;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool isNarrow = _isNarrowLayout;

    if (!_hasInitializedLayout || isNarrow != _wasNarrowLayout) {
      _isSidebarCollapsed = isNarrow;
      _wasNarrowLayout = isNarrow;
      _hasInitializedLayout = true;
    }
  }

  void _toggleSidebar() {
    if (_isNarrowLayout) {
      widget.onToggleSidebar?.call();
      return;
    }

    setState(() {
      _isSidebarCollapsed = !_isSidebarCollapsed;
    });

    widget.onToggleSidebar?.call();
  }

  void _selectDestination(AppDestination destination) {
    widget.onDestinationSelected?.call(destination);

    if (_isNarrowLayout) {
      Navigator.of(context).pop();
    }
  }

  Widget _buildSidebar({
    required bool collapsed,
  }) {
    return AppSidebar(
      current: widget.currentDestination,
      collapsed: collapsed,
      onToggleCollapsed: _isNarrowLayout ? null : _toggleSidebar,
      onSelect: widget.onDestinationSelected == null
          ? null
          : _selectDestination,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isNarrow = _isNarrowLayout;

    return Scaffold(
      backgroundColor: scheme.surface,

      // On narrow screens, the sidebar becomes a navigation drawer.
      drawer: isNarrow
          ? Drawer(
              width: AppBreakpoints.sidebarWidth,
              child: SafeArea(
                child: _buildSidebar(collapsed: false),
              ),
            )
          : null,

      body: Row(
        children: <Widget>[
          if (!isNarrow) ...<Widget>[
            _buildSidebar(collapsed: _isSidebarCollapsed),
            VerticalDivider(
              thickness: 1,
              width: 1,
              color: scheme.outlineVariant,
            ),
          ],

          Expanded(
            child: Column(
              children: <Widget>[
                Builder(
                  builder: (scaffoldContext) {
                    return AppTopBar(
                      onToggleSidebar: isNarrow
                          ? () => Scaffold.of(scaffoldContext).openDrawer()
                          : _toggleSidebar,
                    );
                  },
                ),

                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(
                      isNarrow ? AppSpacing.sm : AppSpacing.lg,
                    ),
                    child: widget.child,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
