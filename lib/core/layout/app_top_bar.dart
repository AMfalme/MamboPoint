
import 'package:flutter/material.dart';

import '../widgets/mambo_logo.dart';

/// Shared application top navigation bar.
///
/// Displays the MamboPoint branding and provides a sidebar toggle
/// when a callback is supplied.
class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    this.onToggleSidebar,
  });

  final VoidCallback? onToggleSidebar;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surface,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                if (onToggleSidebar != null) ...<Widget>[
                  IconButton(
                    tooltip: 'Toggle navigation',
                    onPressed: onToggleSidebar,
                    icon: const Icon(Icons.menu),
                  ),
                  const SizedBox(width: 8),
                ],
                const MamboLogo(markSize: 36),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
