// Smoke test for the public landing page.
//
// Login/Signup is the application landing page (`/`): an unauthenticated
// visitor must land on it directly — not on the Shop and not in the POS
// shell — with Sign In / Register actions available. Private-area coverage
// lives in test/features/shop/shop_landing_test.dart; data-path coverage
// lives in product_list_notifier_test.dart and the model/util tests.

import 'dart:async';
import 'dart:ui' show Size;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/products/data/product_reader.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/main.dart';
import 'package:mambopoint/models/product.dart';

/// A reader that always fails, so the Shop error state (not a crash and
/// not a login redirect) is what gets exercised.
class _FailingReader implements ProductReader {
  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async {
    throw StateError('simulated unloadable catalogue');
  }

  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = 50,
  }) async {
    throw StateError('simulated unloadable catalogue');
  }

  @override
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}

void main() {
  setUpAll(() async {
    // Mirrors main(): non-en_US date symbols must be initialized before any
    // DateFormat use, otherwise intl throws LocaleDataException.
    await initializeDateFormatting('en', null);
  });

  testWidgets('App boots into the Login/Signup landing page', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productReaderProvider.overrideWithValue(_FailingReader()),
          requireBusinessIdProvider.overrideWithValue('preview-business'),
          currentUserRoleProvider.overrideWithValue(null),
          authStateChangesProvider.overrideWith(
            (ref) => Stream<User?>.value(null),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The Login/Signup page is showing — not the Shop, not the POS shell.
    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(find.text('Sign in with Email'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);
    expect(find.text('MamboPoint Store'), findsNothing);
    expect(find.text('Products'), findsNothing);
    expect(find.text('Dashboard'), findsNothing);
  });

  testWidgets('Login page does not fetch the Shop catalogue', (
    WidgetTester tester,
  ) async {
    bool publicFetched = false;
    bool dashboardFetched = false;

    final capturingReader = _CapturingReader(
      onPublicFetch: () => publicFetched = true,
      onDashboardFetch: () => dashboardFetched = true,
    );

    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productReaderProvider.overrideWithValue(capturingReader),
          requireBusinessIdProvider.overrideWithValue('preview-business'),
          currentUserRoleProvider.overrideWithValue(null),
          authStateChangesProvider.overrideWith(
            (ref) => Stream<User?>.value(null),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The Login/Signup page shows and does not touch the Shop catalogue.
    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(publicFetched, isFalse);
    expect(dashboardFetched, isFalse);
  });
}

/// Reader that records which catalogue entry point the Shop used.
class _CapturingReader implements ProductReader {
  _CapturingReader({required this.onPublicFetch, required this.onDashboardFetch});

  final VoidCallback onPublicFetch;
  final VoidCallback onDashboardFetch;

  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async {
    onDashboardFetch();
    return ProductQueryResult.empty;
  }

  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = 50,
  }) async {
    onPublicFetch();
    return const <Product>[];
  }

  @override
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}
