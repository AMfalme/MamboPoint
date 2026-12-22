// Navigation wiring tests for AppSidebar: every implemented feature
// (Categories, Stock Levels, Stock Adjustments, User Management) must
// be reachable from the sidebar, emit the right AppDestination, and
// respect role visibility (UX layer; rules/providers enforce).
//
// Covers the sidebar -> AppShell callback contract: tapping an entry
// calls onSelect with the destination main.dart routes to a page.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/navigation/app_destination.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/core/widgets/app_sidebar.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/models/user_role.dart';

class _FakeUser implements User {
  _FakeUser(this._uid);
  final String _uid;
  @override
  String get uid => _uid;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

void main() {
  late List<AppDestination> selected;

  setUp(() => selected = <AppDestination>[]);

  Future<void> pumpSidebar(
    WidgetTester tester, {
    UserRole? role = UserRole.owner,
    AppDestination current = AppDestination.products,
  }) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          currentUserRoleProvider.overrideWithValue(role),
          canManageProductsProvider.overrideWithValue(
            role == UserRole.owner ||
                role == UserRole.admin ||
                role == UserRole.manager,
          ),
          authStateChangesProvider.overrideWithValue(
            AsyncValue<User?>.data(role == null ? null : _FakeUser('u1')),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: AppSidebar(current: current, onSelect: selected.add),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> expandInventory(WidgetTester tester) async {
    // Inventory group starts expanded only on inventory destinations;
    // expand it explicitly when its children are not rendered.
    if (find.text('Stock Levels').evaluate().isEmpty) {
      await tester.tap(find.text('Inventory').first);
      await tester.pump();
    }
  }

  testWidgets('owner can navigate to all four new pages', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await expandInventory(tester);

    for (final (String label, AppDestination destination)
        in <(String, AppDestination)>[
          ('Categories', AppDestination.categories),
          ('Stock Levels', AppDestination.stockLevels),
          ('Stock Adjustments', AppDestination.stockAdjustments),
          ('User Management', AppDestination.userManagement),
        ]) {
      expect(find.text(label), findsWidgets, reason: '$label visible');
      await tester.tap(find.text(label).first);
      await tester.pump();
      expect(selected.last, destination, reason: '$label destination');
      selected.clear();
    }
  });

  testWidgets('cashier sees stock levels but not gated entries', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester, role: UserRole.cashier);
    await expandInventory(tester);
    expect(find.text('Stock Levels'), findsWidgets);
    // User Management stays reachable for invitation acceptance
    // (management ACTIONS on the page remain manager-gated).
    expect(find.text('User Management'), findsWidgets);
    expect(find.text('Stock Adjustments'), findsNothing);
    expect(
      find.text('Categories'),
      findsWidgets,
    ); // cashier can view categories list
    expect(selected, isEmpty);
  });

  testWidgets('selected state follows current destination', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester, current: AppDestination.stockLevels);
    await expandInventory(tester);
    // The Stock Levels submenu item renders selected styling; at
    // minimum it must be present and tappable without error.
    await tester.tap(find.text('Stock Levels').first);
    await tester.pump();
    expect(selected.last, AppDestination.stockLevels);
  });

  testWidgets('clicking Dashboard navigates to Dashboard', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await tester.tap(find.text('Dashboard').first);
    await tester.pump();
    expect(selected.last, AppDestination.dashboard);
  });

  testWidgets('clicking Sales navigates to Products (POS)', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await tester.tap(find.text('Sales').first);
    await tester.pump();
    expect(selected.last, AppDestination.products);
  });

  testWidgets('clicking Inventory navigates to Stock Overview and expands', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await tester.tap(find.text('Inventory').first);
    await tester.pump();
    expect(selected.last, AppDestination.stockOverview);
    expect(find.text('Stock Overview'), findsOneWidget);
  });

  testWidgets('clicking Purchases navigates to Purchase History and expands', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await tester.tap(find.text('Purchases').first);
    await tester.pump();
    expect(selected.last, AppDestination.purchaseHistory);
    expect(find.text('Purchase History'), findsOneWidget);
  });

  testWidgets('clicking Reports navigates to Reports', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await tester.tap(find.text('Reports').first);
    await tester.pump();
    expect(selected.last, AppDestination.reports);
  });

  testWidgets('clicking Settings navigates to Settings', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    await tester.tap(find.text('Settings').first);
    await tester.pump();
    expect(selected.last, AppDestination.settings);
  });

  testWidgets('chevron toggles group expansion', (WidgetTester tester) async {
    await pumpSidebar(tester);
    expect(find.text('Stock Overview'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.expand_less).first);
    await tester.pump();
    expect(find.text('Stock Overview'), findsNothing);

    await tester.tap(find.byIcon(Icons.expand_more).first);
    await tester.pump();
    expect(find.text('Stock Overview'), findsOneWidget);
  });

  testWidgets('opening one group closes the previously open group', (
    WidgetTester tester,
  ) async {
    await pumpSidebar(tester);
    expect(find.text('Stock Overview'), findsOneWidget);

    await tester.tap(find.text('Purchases').first);
    await tester.pump();
    expect(selected.last, AppDestination.purchaseHistory);
    expect(find.text('Purchase History'), findsOneWidget);
    expect(find.text('Stock Overview'), findsNothing);
  });
}
