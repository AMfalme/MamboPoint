import 'package:flutter/material.dart';

/// A reusable drawer widget for product management screens.
/// Provides consistent navigation drawer across add/edit/product detail pages.
class ProductDrawer extends StatelessWidget {
  const ProductDrawer({
    super.key,
    required this.onMenuItemSelected,
  });

  final ValueChanged<String> onMenuItemSelected;

  static const List<Map<String, dynamic>> _items = [
    {'icon': Icons.home, 'label': 'Dashboard'},
    {'icon': Icons.inventory, 'label': 'Products'},
    {'icon': Icons.category, 'label': 'Categories'},
    {'icon': Icons.person, 'label': 'Profile'},
    {'icon': Icons.logout, 'label': 'Logout'},
  ];

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: colorScheme.primary,
            ),
            child: const Text(
              'MamboPoint',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ..._items.map((item) => ListTile(
            leading: Icon(item['icon'] as IconData),
            title: Text(item['label'] as String),
            onTap: () {
              onMenuItemSelected(item['label'] as String);
              // Close the drawer
              Navigator.of(context).maybePop();
            },
          )),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Profile'),
            onTap: () {
              onMenuItemSelected('Profile');
              Navigator.of(context).maybePop();
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () {
              onMenuItemSelected('Logout');
              Navigator.of(context).maybePop();
            },
          ),
        ],
      ),
    );
  }
}