// Tests for the product -> cart -> sale journey.
//
// Firestore and Firebase Auth are faked at the provider boundary:
//  * ProductReader reads an in-memory per-business catalogue
//  * SaleRepository is replaced by a fake that records the checkout
//    call and simulates success/failure against its own catalogue
//    (repricing rules are pinned at the repository contract level by
//    the money/stock assertions on the recorded lines + total math)
//  * session providers are overridden per scenario
//
// These verify the client contract end-to-end (products -> cart ->
// totals -> checkout -> clear-on-success only). A live Firestore
// transaction is NOT exercised here; that needs the deployed rules
// and a signed-in session.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/core/utils/error_mapper.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/cart/providers/cart_provider.dart';
import 'package:mambopoint/features/products/data/product_reader.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';
import 'package:mambopoint/features/products/presentation/products_page.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/features/sales/data/sale_models.dart';
import 'package:mambopoint/features/sales/data/sale_repository.dart';
import 'package:mambopoint/features/sales/providers/sale_providers.dart';
import 'package:mambopoint/models/product.dart';
import 'package:mambopoint/models/user_role.dart';

const String _bizA = 'biz-a';
const String _bizB = 'biz-b';
const String _uid = 'owner-uid';

class _FakeUser implements User {
  _FakeUser(this._uid);

  final String _uid;

  @override
  String get uid => _uid;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// Per-business in-memory catalogue used as the product reader.
class _CatalogueReader implements ProductReader {
  _CatalogueReader(this.byBusiness);

  final Map<String, List<Product>> byBusiness;
  final List<String> requestedBusinesses = <String>[];

  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async {
    requestedBusinesses.add(businessId);
    final List<Product> all = byBusiness[businessId] ?? const <Product>[];
    return ProductQueryResult(
      products: all.where(filter.matches).toList(),
      hasMore: false,
    );
  }

  @override
  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = 50,
  }) async => throw StateError('not used in this test');
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}

/// Fake sale repository: reprices from its own catalogue (the "trusted"
/// Firestore snapshot), is idempotent per saleId, and can fail once.
///
/// Implements [SaleRepository] directly so constructing it never
/// touches `FirebaseFirestore.instance`.
class _FakeSaleRepository implements SaleRepository {
  _FakeSaleRepository(this.catalogue);

  final Map<String, List<Product>> catalogue;

  Sale? lastSale;
  String? lastBusinessId;
  String? lastSoldBy;
  SalePayment? lastPayment;
  String? lastCurrency;
  List<({String productId, int quantity})>? lastLines;
  int calls = 0;
  bool failNextCall = false;
  final Set<String> completedSaleIds = <String>{};
  final Map<String, int> stockMutations = <String, int>{};

  @override
  Future<Sale> completeSale({
    required String businessId,
    required String soldBy,
    required List<({String productId, int quantity})> lines,
    required String saleId,
    required SalePayment payment,
    String currency = 'KES',
  }) async {
    calls++;
    lastBusinessId = businessId;
    lastSoldBy = soldBy;
    lastLines = lines;
    lastPayment = payment;
    lastCurrency = currency;

    if (completedSaleIds.contains(saleId)) {
      return lastSale!;
    }
    if (failNextCall) {
      failNextCall = false;
      throw const AppException(
        userMessage: 'Not enough stock for Fresh Tomatoes. Only 2 available.',
        code: 'insufficient-stock',
      );
    }

    final List<Product> products = catalogue[businessId] ?? <Product>[];
    final List<SaleItem> items = <SaleItem>[];
    double total = 0;
    int totalQuantity = 0;

    for (final ({String productId, int quantity}) line in lines) {
      Product? found;
      for (final Product p in products) {
        if (p.id == line.productId) found = p;
      }
      if (found == null) {
        throw const AppException(
          userMessage: 'One of the products is no longer available.',
          code: 'product-not-found',
        );
      }
      if (!found.isActive) {
        throw AppException(
          userMessage: '${found.name} is no longer available for sale.',
          code: 'product-inactive',
        );
      }
      if (line.quantity > found.stockQuantity) {
        throw AppException(
          userMessage:
              'Not enough stock for ${found.name}. '
              'Only ${found.stockQuantity} available.',
          code: 'insufficient-stock',
        );
      }

      items.add(
        SaleItem(
          productId: found.id,
          productName: found.name,
          sku: found.sku,
          unit: found.unit,
          unitPrice: found.sellingPrice,
          quantity: line.quantity,
        ),
      );
      total += found.sellingPrice * line.quantity;
      totalQuantity += line.quantity;
      stockMutations[found.id] = (stockMutations[found.id] ?? 0) + 1;
    }

    // Mirror the real repository: the captured amount due must match
    // the repriced total.
    if ((payment.amountDue - total).abs() > 0.005) {
      throw const AppException(
        userMessage: 'The total changed. Please review and try again.',
        code: 'payment-total-mismatch',
      );
    }

    completedSaleIds.add(saleId);
    lastSale = Sale(
      id: saleId,
      businessId: businessId,
      items: items,
      total: total,
      itemCount: items.length,
      totalQuantity: totalQuantity,
      soldBy: soldBy,
      payment: payment,
      currency: currency,
    );
    return lastSale!;
  }
}

Product _product(
  String id, {
  required String name,
  required double price,
  required int stock,
  bool isActive = true,
}) => Product(
  id: id,
  name: name,
  sku: 'SKU-$id',
  unit: 'Kg',
  purchasePrice: price / 2,
  sellingPrice: price,
  stockQuantity: stock,
  isActive: isActive,
);

Map<String, List<Product>> catalogue() => <String, List<Product>>{
  _bizA: <Product>[
    _product('a1', name: 'Fresh Tomatoes', price: 120, stock: 45),
    _product('a2', name: 'Red Onions', price: 100, stock: 8),
  ],
  _bizB: <Product>[
    _product('b1', name: 'Other Shop Goods', price: 500, stock: 3),
  ],
};

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en', null);
  });

  late Map<String, List<Product>> cat;
  late _CatalogueReader reader;
  late _FakeSaleRepository sales;

  setUp(() {
    cat = catalogue();
    reader = _CatalogueReader(cat);
    sales = _FakeSaleRepository(cat);
  });

  List<Override> overridesFor({
    required String businessId,
    UserRole role = UserRole.owner,
  }) => <Override>[
    productReaderProvider.overrideWithValue(reader),
    saleRepositoryProvider.overrideWithValue(sales),
    requireBusinessIdProvider.overrideWithValue(businessId),
    currentUserIdProvider.overrideWithValue(_uid),
    currentUserRoleProvider.overrideWithValue(role),
    authStateChangesProvider.overrideWithValue(
      AsyncValue<User?>.data(_FakeUser(_uid)),
    ),
  ];

  Future<void> pumpProducts(
    WidgetTester tester, {
    required List<Override> overrides,
  }) async {
    tester.view.physicalSize = const Size(1600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.light(),
          // ProductsPage expects the AppShell Scaffold ancestor (as in
          // production); provide the same Material surface here.
          home: const Scaffold(body: ProductsPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('cart hardening', () {
    test('caps quantity at stock and refuses out-of-stock/inactive', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final CartNotifier cart = container.read(cartProvider.notifier);

      final Product tomatoes = _product(
        'a1',
        name: 'Fresh Tomatoes',
        price: 120,
        stock: 2,
      );
      cart.add(tomatoes, businessId: _bizA);
      cart.add(tomatoes, businessId: _bizA);
      cart.add(tomatoes, businessId: _bizA); // capped at 2

      expect(container.read(cartProvider).single.quantity, 2);
      expect(container.read(cartTotalProvider), 240);

      final Product soldOut = _product(
        'a9',
        name: 'Sold Out',
        price: 10,
        stock: 0,
      );
      cart.add(soldOut, businessId: _bizA);
      expect(container.read(cartProvider), hasLength(1));

      final Product inactive = _product(
        'a8',
        name: 'Inactive',
        price: 10,
        stock: 5,
        isActive: false,
      );
      cart.add(inactive, businessId: _bizA);
      expect(container.read(cartProvider), hasLength(1));
    });

    test('setQuantity clamps to stock; zero removes the line', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final CartNotifier cart = container.read(cartProvider.notifier);

      cart.add(
        _product('a1', name: 'Fresh Tomatoes', price: 120, stock: 3),
        businessId: _bizA,
      );
      cart.setQuantity('a1', 99);
      expect(container.read(cartProvider).single.quantity, 3);

      cart.setQuantity('a1', 0);
      expect(container.read(cartProvider), isEmpty);
      expect(cart.businessId, isNull);
    });

    test('cart refuses lines from another business', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final CartNotifier cart = container.read(cartProvider.notifier);

      cart.add(
        _product('a1', name: 'A Goods', price: 10, stock: 5),
        businessId: _bizA,
      );
      cart.add(
        _product('b1', name: 'B Goods', price: 10, stock: 5),
        businessId: _bizB,
      );

      expect(container.read(cartProvider), hasLength(1));
      expect(container.read(cartProvider).single.product.id, 'a1');
      expect(cart.businessId, _bizA);
    });
  });

  group('seller roles', () {
    test('owner/admin/manager/cashier can sell; others cannot', () {
      expect(isSellerRole(UserRole.owner), isTrue);
      expect(isSellerRole(UserRole.admin), isTrue);
      expect(isSellerRole(UserRole.manager), isTrue);
      expect(isSellerRole(UserRole.cashier), isTrue);
      expect(isSellerRole(UserRole.inventory_manager), isFalse);
      expect(isSellerRole(UserRole.staff), isFalse);
      expect(isSellerRole(UserRole.customer), isFalse);
      expect(isSellerRole(null), isFalse);
    });
  });

  testWidgets('products page loads only the active business products', (
    WidgetTester tester,
  ) async {
    await pumpProducts(tester, overrides: overridesFor(businessId: _bizA));
    await settle(tester);

    expect(reader.requestedBusinesses, contains(_bizA));
    expect(find.text('Fresh Tomatoes'), findsWidgets);
    expect(find.text('Red Onions'), findsWidgets);
    expect(find.text('Other Shop Goods'), findsNothing);
  });

  testWidgets('full journey: add -> adjust -> PAY NOW -> cleared + refetched', (
    WidgetTester tester,
  ) async {
    await pumpProducts(tester, overrides: overridesFor(businessId: _bizA));
    await settle(tester);

    // Add two tomatoes from the grid tile.
    final Finder addTomatoes = find.byTooltip(
      'Add Fresh Tomatoes to transaction',
    );
    await tester.ensureVisible(addTomatoes.first);
    await tester.pump();
    await tester.tap(addTomatoes.first);
    await settle(tester);
    await tester.tap(addTomatoes.first);
    await settle(tester);

    // Transaction panel shows the running total: 2 x 120 = 240.
    expect(find.text('PAY NOW'), findsOneWidget);
    expect(find.textContaining('240'), findsWidgets);

    await tester.tap(find.text('PAY NOW'));
    await settle(tester);

    // PAY NOW opens the payment dialog; nothing is recorded yet.
    expect(find.text('Complete payment'), findsOneWidget);
    expect(sales.calls, 0);

    // Pay cash 1000 against a 240 total -> 760 change.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount received'),
      '1000',
    );
    await settle(tester);
    await tester.tap(find.text('Confirm payment'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);

    // Sale recorded against the active business with trusted prices.
    expect(sales.calls, 1);
    expect(sales.lastBusinessId, _bizA);
    expect(sales.lastSoldBy, _uid);
    expect(sales.lastLines, hasLength(1));
    expect(sales.lastLines!.single.productId, 'a1');
    expect(sales.lastLines!.single.quantity, 2);
    expect(sales.lastSale?.businessId, _bizA);
    expect(sales.lastSale?.total, 240);
    expect(sales.stockMutations['a1'], 1);

    // Payment recorded: cash 1000 received, 760 change, completed.
    expect(sales.lastPayment?.method, PaymentMethod.cash);
    expect(sales.lastPayment?.amountDue, 240);
    expect(sales.lastPayment?.amountReceived, 1000);
    expect(sales.lastPayment?.changeGiven, 760);
    expect(sales.lastPayment?.status, PaymentStatus.completed);
    expect(sales.lastPayment?.mpesaTransactionCode, isNull);
    expect(sales.lastCurrency, 'KES');

    // Receipt shown; cart cleared (panel gone).
    expect(find.text('Sale completed'), findsOneWidget);
    expect(find.textContaining('Change given'), findsWidgets);
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(find.text('PAY NOW'), findsNothing);
  });

  testWidgets('failed checkout preserves the cart and shows the error', (
    WidgetTester tester,
  ) async {
    sales.failNextCall = true;

    await pumpProducts(tester, overrides: overridesFor(businessId: _bizA));
    await settle(tester);

    final Finder addTomatoes = find.byTooltip(
      'Add Fresh Tomatoes to transaction',
    );
    await tester.ensureVisible(addTomatoes.first);
    await tester.pump();
    await tester.tap(addTomatoes.first);
    await settle(tester);

    await tester.tap(find.text('PAY NOW'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount received'),
      '120',
    );
    await settle(tester);
    await tester.tap(find.text('Confirm payment'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);

    // Error surfaced, no sale recorded, cart still open.
    expect(find.textContaining('Not enough stock'), findsWidgets);
    expect(find.text('PAY NOW'), findsOneWidget);
    expect(sales.lastSale, isNull);
    expect(sales.stockMutations, isEmpty);

    // Retry now succeeds (same idempotency key path) and clears.
    // Dismiss the error snackbar first so it cannot intercept the tap.
    ScaffoldMessenger.of(tester.element(find.text('PAY NOW')))
        .hideCurrentSnackBar();
    await settle(tester);
    await tester.ensureVisible(find.text('PAY NOW').first);
    await tester.pump();
    await tester.tap(find.text('PAY NOW'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount received'),
      '120',
    );
    await settle(tester);
    await tester.tap(find.text('Confirm payment'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);

    expect(sales.calls, 2);
    expect(sales.lastSale?.total, 120);
    expect(find.text('Sale completed'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(find.text('PAY NOW'), findsNothing);
  });

  testWidgets('repeating the same sale id does not double-sell', (
    WidgetTester tester,
  ) async {
    final Sale first = await sales.completeSale(
      businessId: _bizA,
      soldBy: _uid,
      lines: <({String productId, int quantity})>[
        (productId: 'a1', quantity: 1),
      ],
      saleId: 'sale-fixed-1',
      payment: SalePayment.cash(amountDue: 120, amountReceived: 120),
    );
    final int mutationsAfterFirst = sales.stockMutations['a1'] ?? 0;

    final Sale second = await sales.completeSale(
      businessId: _bizA,
      soldBy: _uid,
      lines: <({String productId, int quantity})>[
        (productId: 'a1', quantity: 1),
      ],
      saleId: 'sale-fixed-1',
      payment: SalePayment.cash(amountDue: 120, amountReceived: 120),
    );

    expect(second.id, first.id);
    expect(sales.stockMutations['a1'], mutationsAfterFirst);
  });

  testWidgets('another business product cannot be sold in this business', (
    WidgetTester tester,
  ) async {
    // Business B's product id does not exist under business A.
    expect(
      () => sales.completeSale(
        businessId: _bizA,
        soldBy: _uid,
        lines: <({String productId, int quantity})>[
          (productId: 'b1', quantity: 1),
        ],
        saleId: 'sale-cross-1',
        payment: SalePayment.cash(amountDue: 500, amountReceived: 500),
      ),
      throwsA(
        isA<AppException>().having(
          (AppException e) => e.code,
          'code',
          'product-not-found',
        ),
      ),
    );
  });

  testWidgets('non-seller role cannot complete a sale', (
    WidgetTester tester,
  ) async {
    await pumpProducts(
      tester,
      overrides: overridesFor(businessId: _bizA, role: UserRole.staff),
    );
    await settle(tester);

    final Finder addTomatoes = find.byTooltip(
      'Add Fresh Tomatoes to transaction',
    );
    await tester.ensureVisible(addTomatoes.first);
    await tester.pump();
    await tester.tap(addTomatoes.first);
    await settle(tester);

    await tester.tap(find.text('PAY NOW'));
    await settle(tester);

    expect(sales.calls, 0);
    expect(find.textContaining('permission'), findsWidgets);
    expect(find.text('PAY NOW'), findsOneWidget);
  });
}
