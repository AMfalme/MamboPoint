
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/layout/app_shell.dart';
import 'core/navigation/app_destination.dart';
import 'core/providers/firebase_providers.dart';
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

  // Check if this is the first visit and redirect to shop if needed
  final prefs = await SharedPreferences.getInstance();
  final hasVisitedBefore = prefs.getBool('has_visited_before') ?? false;
  if (!hasVisitedBefore) {
    await prefs.setBool('has_visited_before', true);
    // Redirect to shop - will be handled by routing
    // We'll use a simple approach: just mark as visited and let the app handle navigation
  }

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
        /// Dynamic role from authentication - removed hardcoded override
        // currentUserRoleProvider.overrideWithValue(
        //   UserRole.manager,
        // ),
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

AppDestination initialDestinationForUser(User? user, WidgetRef ref) {
  if (user == null) {
    return AppDestination.shop;
  }
  final role = ref.watch(currentUserRoleProvider);
  if (role == UserRole.super_admin ||
      role == UserRole.admin) {
    return AppDestination.dashboard;
  }
  if (role == UserRole.manager) {
    return AppDestination.dashboard;
  }
  if (role == UserRole.cashier) {
    return AppDestination.shop;
  }
  if (role == UserRole.inventory_manager) {
    return AppDestination.shop;
  }
  if (role == UserRole.customer) {
    return AppDestination.shop;
  }
  return AppDestination.shop;
}

/// Main application entry point.
///
/// Owns the active navigation destination and provides
/// one shared AppShell for all application pages.
class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  AppDestination _currentDestination = AppDestination.products;
  User? _lastUser;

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
        return const ShopPage();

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
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Set initial destination based on user role
    // authStateChangesProvider returns AsyncValue, so we handle the data state
    final maybeUser = ref.watch(authStateChangesProvider).value;
    if (maybeUser != null) {
      setState(() {
        _currentDestination = initialDestinationForUser(maybeUser, ref);
      });
    } else if (maybeUser == null) {
      setState(() {
        _currentDestination = AppDestination.shop;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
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
      },
    );
  }

  bool _isSuperAdminOrAdmin(WidgetRef ref) {
    final role = ref.watch(currentUserRoleProvider);
    return role != null &&
        (role == UserRole.super_admin || role == UserRole.admin);
  }
}
