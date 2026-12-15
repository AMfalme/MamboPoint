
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
import 'features/auth/presentation/login_page.dart';
import 'features/auth/providers/session_providers.dart';
import 'features/dashboard/presentation/dashboard_page.dart';
import 'features/products/presentation/inventory_dashboard_page.dart';
import 'features/products/presentation/products_page.dart';
import 'features/products/providers/category_providers.dart';
import 'features/products/providers/product_list_provider.dart';
import 'features/shop/presentation/shop_page.dart';
import 'firebase_options.dart';
import 'models/category.dart';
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

/// The destination shown when the app loads (`/`), on browser refresh and
/// after logging out.
///
/// The Shop is the public landing page, so *everyone* starts there —
/// signed out, signed in as a business user, or signed in as a customer.
/// Authorised business users reach their dashboard through the explicit
/// "Dashboard" action on the Shop, never through an automatic redirect.
AppDestination initialDestinationForUser(User? user, WidgetRef ref) {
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
  /// The Shop is the public landing page, so it is always the initial
  /// destination — for signed-out visitors and signed-in users alike.
  AppDestination _currentDestination = AppDestination.shop;

  final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();

  ProviderSubscription<AsyncValue<User?>>? _authSubscription;

  /// Whether the signed-in user may enter the private business area.
  bool get _isBusinessUser =>
      isBusinessUserRole(ref.read(currentUserRoleProvider));

  /// Handles navigation selections from the global sidebar and from the
  /// Shop's "Dashboard" action.
  ///
  /// Private destinations are refused while signed out (or signed in as a
  /// customer): the user is sent to sign in instead of seeing a private
  /// page. `AuthGate` applies the same check again before rendering, and
  /// `firestore.rules` remains the server-side authority.
  void _selectDestination(AppDestination destination) {
    if (destination.requiresAuthentication && !_isBusinessUser) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      );
      return;
    }

    setState(() {
      _currentDestination = destination;
    });
  }

  /// Resolves the currently selected destination to its page.
  Widget _buildCurrentPage() {
    switch (_currentDestination) {
      case AppDestination.shop:
        return ShopPage(
          onOpenDashboard: () =>
              _selectDestination(AppDestination.dashboard),
        );

      case AppDestination.dashboard:
        return const DashboardPage();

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
    _currentDestination = AppDestination.shop;

    // Logging out returns to the public Shop at `/`. Listening (rather
    // than watching in didChangeDependencies) also covers sign-out from
    // anywhere in the app, not just on the first frame.
    _authSubscription = ref.listenManual<AsyncValue<User?>>(
      authStateChangesProvider.select((AsyncValue<User?> value) => value),
      (AsyncValue<User?>? previous, AsyncValue<User?> next) {
        if (next is AsyncData<User?> && next.value == null) {
          _resetToShop();
        }
      },
    );
  }

  @override
  void dispose() {
    _authSubscription?.close();
    super.dispose();
  }

  void _resetToShop() {
    // Clear any pushed routes (e.g. a LoginPage pushed over the Shop) so
    // the user lands back on the public storefront.
    _navigatorKey.currentState?.popUntil((Route<dynamic> route) => route.isFirst);

    if (!mounted) return;
    setState(() {
      _currentDestination = AppDestination.shop;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isPublicDestination =
        !_currentDestination.requiresAuthentication;

    return Consumer(
      builder: (context, ref, child) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: 'Mambo Point',
          theme: AppTheme.light(),
          // The public Shop renders bare (its own AppBar, guest cart and
          // Sign In / Register actions) — no POS sidebar for visitors.
          // Private destinations render inside the shared AppShell and are
          // gated by AuthGate.
          home: isPublicDestination
              ? _buildCurrentPage()
              : AuthGate(
                  destination: _currentDestination,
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
}
