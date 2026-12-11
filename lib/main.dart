
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/layout/app_shell.dart';
import 'core/navigation/app_destination.dart';
import 'core/preview/preview_data.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/auth/providers/session_providers.dart';
import 'features/products/presentation/inventory_dashboard_page.dart';
import 'features/products/presentation/products_page.dart';
import 'features/products/providers/category_providers.dart';
import 'features/products/providers/product_list_provider.dart';
import 'features/shop/presentation/shop_page.dart';
import 'firebase_options.dart';
import 'models/category.dart';
import 'models/user_role.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('en', null);

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await testFirestore();

  runApp(
    ProviderScope(
      overrides: [
        // Review mode: use the in-memory product catalogue.
        productReaderProvider.overrideWithValue(
          PreviewProductReader(),
        ),
        requireBusinessIdProvider.overrideWithValue(
          PreviewCatalog.businessId,
        ),
        currentUserRoleProvider.overrideWithValue(
          UserRole.manager,
        ),
        categoriesProvider.overrideWith(
          (ref) => Stream<List<Category>>.value(
            PreviewCatalog.categories,
          ),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

Future<void> testFirestore() async {
  try {
    final firestore = FirebaseFirestore.instance;

    await firestore.collection('connection_tests').add({
      'message': 'MamboPoint Firebase connection successful',
      'timestamp': FieldValue.serverTimestamp(),
    });

    print('SUCCESS: Firestore write completed!');
  } catch (e) {
    print('FIRESTORE ERROR: $e');
  }
}

/// Main application entry point.
///
/// Owns the active navigation destination and provides
/// one shared AppShell for all application pages.
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  AppDestination _currentDestination = AppDestination.products;

  /// Handles navigation selections from the global sidebar.
  void _selectDestination(AppDestination destination) {
    setState(() {
      _currentDestination = destination;
    });
  }

  /// Resolves the currently selected destination to its page.
  Widget _buildCurrentPage() {
    switch (_currentDestination) {
      case AppDestination.shop:
        return ShopPage();

      case AppDestination.products:
        return const ProductsPage();

      case AppDestination.stockOverview:
        return const InventoryDashboardPage();

      default:
        return Center(
          child: Text(
            '${_currentDestination.label} is coming soon.',
            style: const TextStyle(fontSize: 16),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mambo Point',
      theme: AppTheme.light(),
      home: AuthGate(
        child: AppShell(
          currentDestination: _currentDestination,
          onDestinationSelected: _selectDestination,
          child: _buildCurrentPage(),
        ),
      ),
    );
  }
}
