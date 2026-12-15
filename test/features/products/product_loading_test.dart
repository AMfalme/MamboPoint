// Loading-path tests for the private Products list and the public Shop.
//
// Covers the failure modes behind "products won't load":
//  * repository error mapping keeps the Firebase code distinguishable
//    (permission-denied vs failed-precondition/missing-index vs generic)
//  * the Shop provider propagates errors (no silent empty catalogue)
//  * Shop loading / empty / error+retry states render correctly
//  * the private list surfaces reader failures as an error state and
//    recovers on refresh
//  * a missing business id fails fast with a no-session AppException
//  * the public projection drops private fields
//
// Firebase is faked at the provider boundary; no backend is touched
// and no emulator is required. Live rules/index behaviour is NOT
// proven by these tests (see the task report).

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/utils/error_mapper.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/products/data/product_reader.dart';
import 'package:mambopoint/features/products/data/product_repository.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';
import 'package:mambopoint/features/products/presentation/products_page.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/features/shop/presentation/shop_page.dart';
import 'package:mambopoint/features/shop/providers/shop_providers.dart';
import 'package:mambopoint/models/product.dart';

/// Reader whose public/private reads can be made to fail or stall.
class _ControllableReader implements ProductReader {
  Object? publicError;
  Object? privateError;
  Completer<List<Product>>? publicCompleter;
  List<Product> publicProducts = const <Product>[];
  List<Product> privateProducts = const <Product>[];
  int publicCalls = 0;
  int privateCalls = 0;

  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = 50,
  }) async {
    publicCalls++;
    if (publicCompleter != null) return publicCompleter!.future;
    if (publicError != null) throw publicError!;
    return publicProducts;
  }

  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async {
    privateCalls++;
    if (privateError != null) throw privateError!;
    return ProductQueryResult(products: privateProducts, hasMore: false);
  }

  @override
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}

Product _shopProduct() => Product(
  id: 'p1',
  businessId: 'biz-1',
  ownerId: 'owner-1',
  name: 'Fresh Tomatoes',
  sku: 'TOM-001',
  categoryName: 'Vegetables',
  sellingPrice: 120,
  purchasePrice: 80,
  stockQuantity: 45,
  lowStockThreshold: 10,
  imageUrl: 'https://example.com/tomato.png',
  imagePublicId: 'mambopoint/products/biz-1/abc',
  imageFormat: 'png',
  imageWidth: 800,
  imageHeight: 600,
  imageResourceType: 'image',
  isPublic: true,
  createdBy: 'owner-1',
  updatedBy: 'owner-1',
);

void main() {
  group('error mapping stays distinguishable (mapError)', () {
    test('permission-denied maps to the no-permission copy, code kept', () {
      final AppException mapped = mapError(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Missing or insufficient permissions.',
        ),
        fallbackMessage: ErrorMessages.loadProducts,
      );
      expect(mapped.userMessage, ErrorMessages.noPermission);
      expect(mapped.code, 'permission-denied');
      expect(mapped.technicalMessage, contains('Missing or insufficient'));
    });

    test('missing index (failed-precondition) is NOT a connection error', () {
      final AppException mapped = mapError(
        FirebaseException(
          plugin: 'cloud_firestore',
          code: 'failed-precondition',
          message: 'The query requires an index.',
        ),
        fallbackMessage: ErrorMessages.loadProducts,
      );
      expect(mapped.userMessage, ErrorMessages.loadProducts);
      expect(mapped.userMessage, isNot(ErrorMessages.unreachable));
      expect(mapped.code, 'failed-precondition');
    });

    test('unavailable still maps to the connection copy', () {
      final AppException mapped = mapError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        fallbackMessage: ErrorMessages.loadProducts,
      );
      expect(mapped.userMessage, ErrorMessages.unreachable);
      expect(mapped.code, 'unavailable');
    });
  });

  group('public projection (redactForPublicShop)', () {
    test('drops private fields, keeps storefront fields', () {
      final Product redacted = ProductRepository.redactForPublicShop(
        _shopProduct(),
      );
      expect(redacted.purchasePrice, 0);
      expect(redacted.lowStockThreshold, 0);
      expect(redacted.ownerId, '');
      expect(redacted.imagePublicId, isNull);
      expect(redacted.imageFormat, isNull);
      expect(redacted.imageWidth, isNull);
      expect(redacted.createdBy, isNull);
      expect(redacted.updatedBy, isNull);
      expect(redacted.nameTokens, isEmpty);
      expect(redacted.name, 'Fresh Tomatoes');
      expect(redacted.sellingPrice, 120);
      expect(redacted.stockQuantity, 45);
      expect(redacted.imageUrl, 'https://example.com/tomato.png');
      expect(redacted.isPubliclyVisible, isTrue);
    });
  });

  group('Shop provider (productAsyncProvider)', () {
    test(
      'propagates a repository permission error (no silent empty)',
      () async {
        final _ControllableReader reader = _ControllableReader()
          ..publicError = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'Missing or insufficient permissions.',
          );
        final ProviderContainer container = ProviderContainer(
          overrides: [productReaderProvider.overrideWithValue(reader)],
        );
        addTearDown(container.dispose);

        // Trigger the provider, then flush microtasks so its future
        // completes with the error (awaiting `.future` directly can
        // hang against a not-yet-listened provider in this Riverpod
        // version).
        container.listen(productAsyncProvider, (_, _) {});
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        final AsyncValue<List<Product>> state = container.read(
          productAsyncProvider,
        );
        expect(state.hasError, isTrue);
        // Riverpod 3 wraps provider throws in ProviderException;
        // unwrap before inspecting (exactly what mapError() does).
        expect(
          unwrapError(state.error!).toString(),
          contains('permission-denied'),
        );
      },
    );

    test('returns the public products on success', () async {
      final _ControllableReader reader = _ControllableReader()
        ..publicProducts = <Product>[_shopProduct()];
      final ProviderContainer container = ProviderContainer(
        overrides: [productReaderProvider.overrideWithValue(reader)],
      );
      addTearDown(container.dispose);

      final List<Product> products = await container.read(
        productAsyncProvider.future,
      );
      expect(products, hasLength(1));
      expect(products.single.name, 'Fresh Tomatoes');
      expect(reader.publicCalls, 1);
    });
  });

  group('Shop page states', () {
    late _ControllableReader reader;

    setUp(() => reader = _ControllableReader());

    Future<void> pumpShop(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            productReaderProvider.overrideWithValue(reader),
            authStateChangesProvider.overrideWithValue(
              const AsyncValue<User?>.data(null),
            ),
            requireBusinessIdProvider.overrideWithValue('biz-1'),
            currentUserRoleProvider.overrideWithValue(null),
            needsBusinessSetupProvider.overrideWithValue(false),
          ],
          child: const MaterialApp(home: ShopPage()),
        ),
      );
    }

    testWidgets('shows a spinner while the public load is pending', (
      WidgetTester tester,
    ) async {
      reader.publicCompleter = Completer<List<Product>>();
      await pumpShop(tester);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      reader.publicCompleter!.complete(const <Product>[]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('shows the mapped error + Retry, and Retry reloads', (
      WidgetTester tester,
    ) async {
      reader.publicError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
      await pumpShop(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.text(ErrorMessages.noPermission), findsOneWidget);
      expect(find.textContaining('Missing or insufficient'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Retry'), findsOneWidget);

      reader.publicError = null;
      reader.publicProducts = <Product>[_shopProduct()];
      await tester.tap(find.widgetWithText(ElevatedButton, 'Retry'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.text('Fresh Tomatoes'), findsOneWidget);
    });

    testWidgets('shows the empty state for an empty public catalogue', (
      WidgetTester tester,
    ) async {
      reader.publicProducts = const <Product>[];
      await pumpShop(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('No products found.'), findsOneWidget);
    });
  });

  group('private Products list (productListProvider)', () {
    test(
      'surfaces a reader failure as an error state, then recovers',
      () async {
        final _ControllableReader reader = _ControllableReader()
          ..privateError = FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'Missing or insufficient permissions.',
          );
        final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            productReaderProvider.overrideWithValue(reader),
            requireBusinessIdProvider.overrideWithValue('biz-1'),
          ],
        );
        addTearDown(container.dispose);

        container.listen(productListProvider, (_, _) {});
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(container.read(productListProvider).hasError, isTrue);

        reader.privateError = null;
        reader.privateProducts = <Product>[_shopProduct()];
        await container.read(productListProvider.notifier).refresh();
        final state = container.read(productListProvider);
        expect(state.hasError, isFalse);
        expect(state.value!.products, hasLength(1));
      },
    );

    testWidgets('Products page shows its error state, Retry recovers', (
      WidgetTester tester,
    ) async {
      final _ControllableReader reader = _ControllableReader()
        ..privateError = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Missing or insufficient permissions.',
        );
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            productReaderProvider.overrideWithValue(reader),
            requireBusinessIdProvider.overrideWithValue('biz-1'),
            currentUserRoleProvider.overrideWithValue(null),
          ],
          // ProductsPage expects the app shell's Scaffold/Material
          // ancestor (provided by AppShell in production).
          child: const MaterialApp(home: Scaffold(body: ProductsPage())),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(ErrorMessages.noPermission), findsWidgets);

      reader.privateError = null;
      reader.privateProducts = <Product>[_shopProduct()];
      final Finder retry = find.text('Try again');
      expect(retry, findsWidgets);
      await tester.tap(retry.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Fresh Tomatoes'), findsWidgets);
    });
  });

  group('invalid business id', () {
    test('missing business id throws a no-session AppException', () {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          authStateChangesProvider.overrideWithValue(
            const AsyncValue<User?>.data(null),
          ),
        ],
      );
      addTearDown(container.dispose);

      Object? caught;
      try {
        container.read(requireBusinessIdProvider);
      } catch (e) {
        caught = e;
      }
      expect(caught, isNotNull);
      // Riverpod 3 wraps provider throws in ProviderException.
      final Object unwrapped = unwrapError(caught!);
      expect(unwrapped, isA<AppException>());
      expect((unwrapped as AppException).code, 'no-session');
    });
  });
}
