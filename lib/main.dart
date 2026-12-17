import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/layout/app_shell.dart';
import 'core/navigation/app_destination.dart';
import 'core/providers/firebase_providers.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/auth/presentation/login_page.dart';
import 'features/auth/providers/session_providers.dart';
import 'features/dashboard/presentation/dashboard_page.dart';
import 'features/products/presentation/categories_page.dart';
import 'features/products/presentation/inventory_dashboard_page.dart';
import 'features/products/presentation/products_page.dart';
import 'features/products/presentation/stock_levels_page.dart';
import 'features/business/presentation/user_management_page.dart';
import 'features/sales/presentation/stock_adjustments_page.dart';
import 'features/shop/presentation/shop_page.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('en', null);

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Production wiring: the default providers already read real Firestore
  // data for the signed-in user's active business (membership-derived
  // requireBusinessIdProvider, Firestore ProductRepository reader/writer,
  // live categories stream). The in-memory preview catalogue
  // (PreviewProductReader) is retained only for tests via
  // ProviderScope overrides — it must never be installed here.
  runApp(const ProviderScope(child: MyApp()));
}

/// The destination shown when the app loads (`/`), on browser refresh and
/// after logging out.
///
/// The Login/Signup page is the application landing page, so unauthenticated
/// users start there. Authenticated business users are redirected to their
/// Dashboard by [AuthGate].
AppDestination initialDestinationForUser(User? user, WidgetRef ref) {
  return AppDestination.loginAndSignup;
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
  /// The Login/Signup page is the application landing page, so it is always
  /// the initial destination for unauthenticated users.
  AppDestination _currentDestination = AppDestination.loginAndSignup;

  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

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
          onOpenDashboard: () => _selectDestination(AppDestination.dashboard),
        );

      case AppDestination.loginAndSignup:
        return const LoginPage();

      case AppDestination.dashboard:
        return const DashboardPage();

      case AppDestination.products:
        return const ProductsPage();

      case AppDestination.stockOverview:
        return const InventoryDashboardPage();

      case AppDestination.categories:
        return const CategoriesPage();

      case AppDestination.stockLevels:
        return StockLevelsPage(onSelectDestination: _selectDestination);

      case AppDestination.stockAdjustments:
        return const StockAdjustmentsPage();

      case AppDestination.userManagement:
        return const UserManagementPage();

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

    // If the user is already authenticated, start on the Dashboard;
    // otherwise start on the Login/Signup landing page.
    final authValue = ref.read(authStateChangesProvider);
    if (authValue is AsyncData<User?> && authValue.value != null) {
      _currentDestination = AppDestination.dashboard;
    } else {
      _currentDestination = AppDestination.loginAndSignup;
    }

    // Logging out returns to the Login/Signup page at `/`. Listening (rather
    // than watching in didChangeDependencies) also covers sign-out from
    // anywhere in the app, not just on the first frame. Signing in from the
    // landing page redirects to the Dashboard.
    _authSubscription = ref.listenManual<AsyncValue<User?>>(
      authStateChangesProvider.select((AsyncValue<User?> value) => value),
      (AsyncValue<User?>? previous, AsyncValue<User?> next) {
        if (next is AsyncData<User?>) {
          if (next.value == null) {
            _resetToLogin();
          } else if (_currentDestination == AppDestination.loginAndSignup) {
            setState(() {
              _currentDestination = AppDestination.dashboard;
            });
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _authSubscription?.close();
    super.dispose();
  }

  void _resetToLogin() {
    // Clear any pushed routes (e.g. a page pushed over Login/Signup) so
    // the user lands back on the application landing page.
    _navigatorKey.currentState?.popUntil(
      (Route<dynamic> route) => route.isFirst,
    );

    if (!mounted) return;
    setState(() {
      _currentDestination = AppDestination.loginAndSignup;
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
          // The Login/Signup page renders bare (its own Sign In / Register
          // form) — no POS sidebar for visitors. Private destinations render
          // inside the shared AppShell and are gated by AuthGate.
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
