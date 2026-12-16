// Widget tests for the read-only Stock Levels page.
//
// Reuses the product-list fake pattern: an in-memory ProductReader
// feeding productListProvider, so classification/summaries/sort are
// exercised against the same Product.stockStatus the POS uses.
// Verifies: summary counts, out/low/in classification, search,
// status filter, quantity sort, and read-only behaviour. The only
// TextField is the page search box.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/products/data/product_reader.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';
import 'package:mambopoint/features/products/presentation/stock_levels_page.dart';
import 'package:mambopoint/features/products/providers/category_providers.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/models/category.dart';
import 'package:mambopoint/models/product.dart';
import 'package:mambopoint/models/user_role.dart';

const String _biz = 'biz-1';
const String _uid = 'owner-1';

class _FakeUser implements User {
  _FakeUser(this._uid);
  final String _uid;
  @override
  String get uid => _uid;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeReader implements ProductReader {
  _FakeReader(this.catalog);
  final List<Product> catalog;

  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async {
    final List<Product> matches = catalog.where(filter.matches).toList()
      ..sort((a, b) => a.nameLower.compareTo(b.nameLower));
    return ProductQueryResult(products: matches, hasMore: false);
  }

  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = 50,
  }) async => const <Product>[];

  @override
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}

Product _p(
  String id, {
  required String name,
  required int stock,
  int threshold = 5,
  double cost = 60,
  String? categoryId,
}) => Product(
  id: id,
  businessId: _biz,
  ownerId: _uid,
  name: name,
  sku: 'SKU-$id',
  categoryId: categoryId,
  categoryName: categoryId == null ? null : 'Cat $categoryId',
  purchasePrice: cost,
  sellingPrice: cost * 2,
  stockQuantity: stock,
  lowStockThreshold: threshold,
  updatedAt: DateTime(2026, 12, 1),
);

void main() {
  late _FakeReader reader;

  setUp(() {
    reader = _FakeReader(<Product>[
      _p('a1', name: 'Apples', stock: 20, categoryId: 'c1'),
      _p('a2', name: 'Apricots', stock: 3, categoryId: 'c1'), // low (<=5)
      _p('a3', name: 'Avocados', stock: 0, categoryId: 'c2'), // out
      _p('a4', name: 'Bananas', stock: 6), // in stock
    ]);
  });

  List<Override> overridesFor({UserRole role = UserRole.owner}) => <Override>[
    productReaderProvider.overrideWithValue(reader),
    requireBusinessIdProvider.overrideWithValue(_biz),
    currentUserIdProvider.overrideWithValue(_uid),
    currentUserRoleProvider.overrideWithValue(role),
    authStateChangesProvider.overrideWithValue(
      AsyncValue<User?>.data(_FakeUser(_uid)),
    ),
    categoriesProvider.overrideWith(
      (ref) => Stream<List<Category>>.value(<Category>[
        Category(id: 'c1', name: 'Fruit One'),
        Category(id: 'c2', name: 'Fruit Two'),
      ]),
    ),
  ];

  Future<void> pumpPage(
    WidgetTester tester, {
    UserRole role = UserRole.owner,
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesFor(role: role),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: StockLevelsPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  String richTextOf(WidgetTester tester) => tester
      .widgetList<RichText>(find.byType(RichText))
      .map((RichText r) => r.text.toPlainText())
      .join(' | ');

  testWidgets('summaries classify by threshold correctly', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    final String summary = richTextOf(tester);
    expect(summary, contains('Active products: 4'));
    expect(summary, contains('In stock: 2'));
    expect(summary, contains('Low stock: 1'));
    expect(summary, contains('Out of stock: 1'));
    // Valuation: 20*60 + 3*60 + 0 + 6*60 = 1740 (formatted).
    expect(summary, contains('1,740'));
  });

  testWidgets('status chip filters; search filters', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.text('Low stock').first);
    await tester.pump();
    expect(find.text('Apricots'), findsOneWidget);
    expect(find.text('Apples'), findsNothing);

    await tester.tap(find.text('All stock'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'ban');
    await tester.pump();
    expect(find.text('Bananas'), findsOneWidget);
    expect(find.text('Apples'), findsNothing);
  });

  testWidgets('quantity sort ascending by default', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    final List<String> names = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data ?? '')
        .where(
          (String s) =>
              <String>{'Apples', 'Apricots', 'Avocados', 'Bananas'}.contains(s),
        )
        .toList();
    expect(names, <String>['Avocados', 'Apricots', 'Bananas', 'Apples']);
  });

  testWidgets('page is read-only: no stock editing fields', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(find.byType(TextField), findsOneWidget); // search only
    expect(reader.catalog.singleWhere((p) => p.id == 'a1').stockQuantity, 20);
  });
}
