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
import 'models/account_type.dart';
import 'models/app_user.dart';
import 'features/dashboard/presentation/dashboard_page.dart';
import 'features/dashboard/presentation/dashboard_starter_page.dart';
import 'features/products/presentation/categories_page.dart';
import 'features/products/presentation/inventory_dashboard_page.dart';
import 'features/products/presentation/products_page.dart';
import 'features/products/presentation/stock_levels_page.dart';
import 'features/reports/presentation/reports_page.dart';
import 'features/business/presentation/user_management_page.dart';
import 'features/sales/presentation/stock_adjustments_page.dart';
import 'features/sales/presentation/sales_history_page.dart';
import 'features/purchases/presentation/add_purchase_page.dart';
import 'features/purchases/presentation/purchase_history_page.dart';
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
  ProviderSubscription<AsyncValue<AppUser?>>? _profileSubscription;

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

      case AppDestination.purchases:
        return const AddPurchasePage();
      case AppDestination.purchaseHistory:
        return PurchaseHistoryPage();
      case AppDestination.sales:
        return const SalesHistoryPage();

      case AppDestination.stockAdjustments:
        return const StockAdjustmentsPage();

      case AppDestination.userManagement:
        return const UserManagementPage();

      case AppDestination.reports:
        return const ReportsPage();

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
    _currentDestination = AppDestination.loginAndSignup;

    // Initial destination for app refresh with an existing session:
    // the profile listener below resolves the right page once the profile
    // loads. For now stay on Login/Signup until we know the account type.
    _checkInitialDestination(ref);

    // Sign-out returns to the Login/Signup page at `/`. Sign-in redirects
    // are resolved by [_profileSubscription] once the user profile loads,
    // so we can distinguish business owners (Dashboard) from customers
    // (Shop) without hardcoding account types.
    _authSubscription = ref.listenManual<AsyncValue<User?>>(
      authStateChangesProvider.select((AsyncValue<User?> value) => value),
      (AsyncValue<User?>? previous, AsyncValue<User?> next) {
        if (next is AsyncData<User?>) {
          if (next.value == null) {
            _resetToLogin();
          }
          // Post-login redirect is handled by _profileSubscription.
        }
      },
    );

    // Resolves the post-login landing page from the user's account type
    // and business membership, reading live Firestore profile data.
    _profileSubscription = ref.listenManual<AsyncValue<AppUser?>>(
      currentUserProfileProvider,
      (_, AsyncValue<AppUser?> next) {
        _redirectAfterSignIn(ref, next);
      },
    );
  }

  /// Checks the initial auth/profile state on app refresh so a returning
  /// user lands on the correct page without waiting for a stream emission.
  void _checkInitialDestination(WidgetRef ref) {
    final profileAsync = ref.read(currentUserProfileProvider);
    if (profileAsync is! AsyncData<AppUser?>) return;
    final profile = profileAsync.value;
    if (profile == null) return;
    _applyRedirect(ref, profile);
  }

  /// Redirects a newly signed-in user based on account type and business:
  /// - Business owner with an existing business → Dashboard
  /// - Business owner without a business → stay on Login/Signup
  ///   (the Signup → CreateBusiness flow handles onboarding)
  /// - Customer → Shop
  void _redirectAfterSignIn(WidgetRef ref, AsyncValue<AppUser?> profileAsync) {
    if (profileAsync is! AsyncData<AppUser?>) return;
    _applyRedirect(ref, profileAsync.value);
  }

  /// Sets [_currentDestination] from the loaded profile. No-op if already
  /// navigated away from Login/Signup (e.g. user clicked a sidebar item).
  void _applyRedirect(WidgetRef ref, AppUser? profile) {
    if (profile == null) return;
    if (_currentDestination != AppDestination.loginAndSignup) return;

    if (profile.accountType == AccountType.businessOwner) {
      final businessId = ref.read(currentBusinessIdProvider);
      if (businessId != null && businessId.isNotEmpty) {
        // Returning business owner → existing business dashboard.
        setState(() {
          _currentDestination = AppDestination.dashboard;
        });
      }
      // New business owner without a business → stay on Login/Signup;
      // the Signup → CreateBusinessPage flow creates their first business.
    } else {
      // Customer → public Shop page.
      setState(() {
        _currentDestination = AppDestination.shop;
      });
    }
  }

  @override
  void dispose() {
    _authSubscription?.close();
    _profileSubscription?.close();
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
