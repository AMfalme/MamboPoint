// Smoke test for the public landing page.
//
// The Shop is the public homepage (`/`): an unauthenticated visitor must
// land on it directly — not on the login page and not in the POS shell —
// with Sign In / Register actions available. Private-area coverage lives
// in test/features/shop/shop_landing_test.dart; data-path coverage lives
// in product_list_notifier_test.dart and the model/util tests.

import 'dart:async';
import 'dart:ui' show Size;

import 'package:firebase_auth/firebase_auth.dart';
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

  testWidgets('App boots into the public Shop landing page', (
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

    // The storefront is showing — not the login page, not the POS shell.
    expect(find.text('MamboPoint Store'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
    expect(find.text('Sign in to your account'), findsNothing);
    expect(find.text('Products'), findsNothing);
  });

  testWidgets('Shop public reads are constrained to active products', (
    WidgetTester tester,
  ) async {
    ProductFilter? seenFilter;

    // Records the filter the Shop actually queries with.
    final capturingReader = _CapturingReader((ProductFilter filter) {
      seenFilter = filter;
    });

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

    expect(seenFilter, isNotNull);
    // The public Firestore rule only permits anonymous reads of active
    // products, so the storefront query must say so server-side.
    expect(seenFilter!.status, ProductStatusFilter.active);
    expect(AppTheme.light(), isNotNull);
  });
}

/// Reader that records the last filter it was asked with.
class _CapturingReader implements ProductReader {
  _CapturingReader(this.onFetch);

  final void Function(ProductFilter filter) onFetch;

  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async {
    onFetch(filter);
    return ProductQueryResult.empty;
  }

  @override
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}
