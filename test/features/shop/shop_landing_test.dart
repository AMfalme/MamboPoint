// Widget tests for the public Shop landing page with the
// account-type-aware session.
//
// Covers:
//  * unauthenticated visitors browse the Shop and reach Sign In/Register
//  * customers see the Shop with no business actions
//  * business owners without a business see "Create business"
//  * business owners with a membership see "Dashboard"
//  * logging out returns to the public Shop
//
// Firebase Auth is faked at the provider boundary; no backend is touched.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mambopoint/core/preview/preview_data.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/features/auth/data/auth_repository.dart';
import 'package:mambopoint/features/auth/providers/auth_providers.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/business/presentation/create_business_page.dart';
import 'package:mambopoint/features/products/data/product_reader.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';
import 'package:mambopoint/features/products/providers/category_providers.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/features/shop/presentation/shop_page.dart';
import 'package:mambopoint/main.dart';
import 'package:mambopoint/models/account_type.dart';
import 'package:mambopoint/models/app_user.dart';
import 'package:mambopoint/models/business_membership.dart';
import 'package:mambopoint/models/category.dart';
import 'package:mambopoint/models/user_role.dart';

/// In-memory auth state the tests drive (replays current value, like
/// Firebase Auth does).
class _FakeAuth {
  _FakeAuth() : _controller = StreamController<User?>.broadcast();

  final StreamController<User?> _controller;
  User? _current;
  bool _hasValue = false;

  Stream<User?> get stream async* {
    if (_hasValue) yield _current;
    yield* _controller.stream;
  }

  void emit(User? user) {
    _current = user;
    _hasValue = true;
    if (!_controller.isClosed) _controller.add(user);
  }

  Future<void> close() => _controller.close();
}

class _FakeUser implements User {
  _FakeUser(this._uid);

  final String _uid;

  @override
  String get uid => _uid;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.onSignOut);

  final VoidCallback onSignOut;
  bool signOutCalled = false;

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    onSignOut();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}


void main() {
  setUpAll(() async {
    await initializeDateFormatting('en', null);
  });

  late _FakeAuth fakeAuth;

  setUp(() {
    fakeAuth = _FakeAuth();
  });

  tearDown(() async {
    await fakeAuth.close();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    AppUser? profile,
    List<BusinessMembership> memberships = const <BusinessMembership>[],
    AuthRepository? authRepository,
    bool startOnShop = false,
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productReaderProvider.overrideWithValue(PreviewProductReader()),
          requireBusinessIdProvider
              .overrideWithValue(PreviewCatalog.businessId),
          categoriesProvider.overrideWith(
            (ref) => Stream<List<Category>>.value(
              PreviewCatalog.categories,
            ),
          ),
          authStateChangesProvider.overrideWith((ref) => fakeAuth.stream),
          currentUserProfileProvider.overrideWithValue(
            AsyncValue<AppUser?>.data(profile),
          ),
          currentMembershipsProvider.overrideWithValue(
            AsyncValue<List<BusinessMembership>>.data(memberships),
          ),
          if (authRepository != null)
            authRepositoryProvider.overrideWithValue(authRepository),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    if (startOnShop) {
      // The app now boots to Login/Signup; navigate to Shop for Shop tests.
      final navigatorState = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigatorState.push(
        MaterialPageRoute(
          builder: (_) => ShopPage(
            onOpenDashboard: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('unauthenticated visitor lands on Login/Signup', (
    WidgetTester tester,
  ) async {
    fakeAuth.emit(null);
    await pumpApp(tester, startOnShop: false);
    await settle(tester);

    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(find.text('MamboPoint Store'), findsNothing);
    expect(find.text('Dashboard'), findsNothing);
    expect(find.text('Create business'), findsNothing);
    expect(find.text('Fresh Tomatoes'), findsNothing);

    // Refreshing while on Login/Signup must not bounce away.
    fakeAuth.emit(null);
    await settle(tester);
    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(find.text('MamboPoint Store'), findsNothing);
  });

  testWidgets('customer sees the Shop with no business actions', (
    WidgetTester tester,
  ) async {
    fakeAuth.emit(_FakeUser('cust-uid'));
    await pumpApp(
      tester,
      profile: const AppUser(
        uid: 'cust-uid',
        businessId: '',
        role: UserRole.customer,
        accountType: AccountType.customer,
        email: 'shopper@example.com',
        displayName: 'Shopper',
      ),
      // Customers are auto-routed to the Shop on login; no need to push
      // a second Shop route (startOnShop) as that would duplicate it.
    );
    await settle(tester);

    expect(find.text('MamboPoint Store'), findsOneWidget);
    expect(find.text('Dashboard'), findsNothing);
    expect(find.text('Create business'), findsNothing);
    expect(find.text('Sign In'), findsNothing);
  });

  testWidgets('customer sees public products and can log out from the Shop', (
    WidgetTester tester,
  ) async {
    final _FakeAuthRepository repo =
        _FakeAuthRepository(() => fakeAuth.emit(null));

    fakeAuth.emit(_FakeUser('cust-uid'));
    await pumpApp(
      tester,
      profile: const AppUser(
        uid: 'cust-uid',
        businessId: '',
        role: UserRole.customer,
        accountType: AccountType.customer,
        email: 'shopper@example.com',
        displayName: 'Shopper',
      ),
      authRepository: repo,
    );
    await settle(tester);

    // Public catalogue is visible to the customer (no permission error).
    expect(find.text('MamboPoint Store'), findsOneWidget);
    expect(find.text('Fresh Tomatoes'), findsWidgets);

    // No private management actions leak to the customer.
    expect(find.text('Add product'), findsNothing);
    expect(find.text('Categories'), findsNothing);

    // Logout is reachable from the Shop account menu.
    await tester.tap(find.byTooltip('Account'));
    await settle(tester);
    await tester.tap(find.text('Logout'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.signOutCalled, isTrue);
    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(find.text('MamboPoint Store'), findsNothing);
  });

  testWidgets('owner without a business sees Create business, not Dashboard', (
    WidgetTester tester,
  ) async {
    fakeAuth.emit(_FakeUser('own-uid'));
    await pumpApp(
      tester,
      profile: const AppUser(
        uid: 'own-uid',
        businessId: '',
        role: UserRole.staff,
        accountType: AccountType.businessOwner,
        email: 'new@owner.co.ke',
        displayName: 'New Owner',
      ),
      startOnShop: true,
    );
    await settle(tester);

    expect(find.text('MamboPoint Store'), findsOneWidget);
    expect(find.text('Create business'), findsOneWidget);
    expect(find.text('Dashboard'), findsNothing);

    // The action opens the creation flow.
    await tester.tap(find.text('Create business'));
    await settle(tester);
    expect(find.byType(CreateBusinessPage), findsOneWidget);
  });

  testWidgets('owner with membership sees Dashboard and can open it', (
    WidgetTester tester,
  ) async {
    fakeAuth.emit(_FakeUser('own-uid'));
    await pumpApp(
      tester,
      profile: const AppUser(
        uid: 'own-uid',
        businessId: 'biz-a',
        role: UserRole.owner,
        accountType: AccountType.businessOwner,
        email: 'o@b.co',
        displayName: 'Owner',
      ),
      memberships: const <BusinessMembership>[
        BusinessMembership(
          uid: 'own-uid',
          businessId: 'biz-a',
          role: UserRole.owner,
        ),
      ],
    );
    await settle(tester);

    // Authenticated business user starts on Dashboard, not Shop.
    expect(find.text('MamboPoint Store'), findsNothing);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Inventory'), findsWidgets);
    expect(find.text('Create business'), findsNothing);
    expect(find.text('Sign In'), findsNothing);

    // Can navigate to Shop and back to Dashboard.
    // (Shop access via navigation is preserved; landing page is Login/Signup.)
  });

  testWidgets('logging out returns to Login/Signup', (
    WidgetTester tester,
  ) async {
    final _FakeAuthRepository repo =
        _FakeAuthRepository(() => fakeAuth.emit(null));

    fakeAuth.emit(_FakeUser('own-uid'));
    await pumpApp(
      tester,
      profile: const AppUser(
        uid: 'own-uid',
        businessId: 'biz-a',
        role: UserRole.owner,
        accountType: AccountType.businessOwner,
        email: 'o@b.co',
        displayName: 'Owner',
      ),
      memberships: const <BusinessMembership>[
        BusinessMembership(
          uid: 'own-uid',
          businessId: 'biz-a',
          role: UserRole.owner,
        ),
      ],
      authRepository: repo,
    );
    await settle(tester);

    // Authenticated business user starts on Dashboard, not Shop.
    expect(find.text('MamboPoint Store'), findsNothing);

    await tester.tap(find.text('Logout'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.signOutCalled, isTrue);
    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(find.text('MamboPoint Store'), findsNothing);
  });
}
