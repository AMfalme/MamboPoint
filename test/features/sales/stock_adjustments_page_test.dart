// Widget tests for Stock Adjustments (history + new-adjustment dialog).
// Repository faked in-memory; covers history rows, correction flow
// arguments, cashier visibility, and the canAdjustStock role gate.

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
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/features/sales/data/sale_models.dart';
import 'package:mambopoint/features/sales/data/stock_adjustment_repository.dart';
import 'package:mambopoint/features/sales/presentation/stock_adjustments_page.dart';
import 'package:mambopoint/features/sales/providers/sale_providers.dart';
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

class _FakeRepo implements StockAdjustmentRepository {
  _FakeRepo(this.history);
  final List<InventoryMovement> history;
  ({String productId, AdjustmentType type, int entered, String? notes})?
  lastCall;
  int calls = 0;

  @override
  Stream<List<InventoryMovement>> watchAdjustments({
    required String businessId,
    int limit = 100,
  }) => Stream<List<InventoryMovement>>.value(history);

  @override
  Future<InventoryMovement> adjustStock({
    required String businessId,
    required String productId,
    required AdjustmentType type,
    required int enteredQuantity,
    required AdjustmentReason reasonCode,
    String? notes,
    String? reference,
    required String adjustedBy,
    required String adjustmentId,
  }) async {
    calls++;
    lastCall = (
      productId: productId,
      type: type,
      entered: enteredQuantity,
      notes: notes,
    );
    final InventoryMovement movement = InventoryMovement(
      id: adjustmentId,
      businessId: businessId,
      productId: productId,
      saleId: '',
      quantityDelta: type == AdjustmentType.increase
          ? enteredQuantity
          : -enteredQuantity,
      resultingStock: 0,
      reason: InventoryMovement.reasonAdjustment,
      createdBy: adjustedBy,
      previousStock: 20,
      adjustmentType: type,
      reasonCode: reasonCode,
      notes: notes,
      reference: reference,
      createdAt: DateTime(2026, 12, 15, 9),
    );
    history.insert(0, movement);
    return movement;
  }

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
  }) async => ProductQueryResult(products: catalog, hasMore: false);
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

Product _tomatoes() => Product(
  id: 'p1',
  businessId: _biz,
  ownerId: _uid,
  name: 'Fresh Tomatoes',
  sku: 'TOM-001',
  unit: 'Kg',
  sellingPrice: 120,
  purchasePrice: 60,
  stockQuantity: 20,
  lowStockThreshold: 5,
);

void main() {
  late _FakeRepo repo;
  late _FakeReader reader;

  setUp(() {
    repo = _FakeRepo(<InventoryMovement>[
      InventoryMovement(
        id: 'adj-1',
        businessId: _biz,
        productId: 'p1',
        saleId: '',
        quantityDelta: -3,
        resultingStock: 17,
        reason: InventoryMovement.reasonAdjustment,
        createdBy: _uid,
        previousStock: 20,
        adjustmentType: AdjustmentType.correction,
        reasonCode: AdjustmentReason.physicalCount,
        notes: 'Counted on shelf',
        createdAt: DateTime(2026, 12, 14, 10, 30),
      ),
    ]);
    reader = _FakeReader(<Product>[_tomatoes()]);
  });

  List<Override> overridesFor({UserRole role = UserRole.owner}) => <Override>[
    stockAdjustmentRepositoryProvider.overrideWithValue(repo),
    productReaderProvider.overrideWithValue(reader),
    requireBusinessIdProvider.overrideWithValue(_biz),
    currentUserIdProvider.overrideWithValue(_uid),
    currentUserRoleProvider.overrideWithValue(role),
    authStateChangesProvider.overrideWithValue(
      AsyncValue<User?>.data(_FakeUser(_uid)),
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
          home: const Scaffold(body: StockAdjustmentsPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('shows history rows with delta and resulting stock', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(find.text('Fresh Tomatoes'), findsOneWidget);
    expect(find.text('Correction'), findsOneWidget);
    expect(find.text('-3'), findsOneWidget);
    expect(find.textContaining('20 → 17'), findsWidgets);
    expect(find.textContaining('Counted on shelf'), findsWidgets);
  });

  testWidgets('new adjustment: correction records movement', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.text('New Adjustment'));
    await tester.pumpAndSettle();
    expect(find.text('New stock adjustment'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Correction'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).first, '17');
    await tester.pump();
    expect(find.textContaining('20 → 17'), findsWidgets);

    await tester.tap(find.text('Record adjustment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.calls, 1);
    expect(repo.lastCall?.type, AdjustmentType.correction);
    expect(repo.lastCall?.entered, 17);
    expect(repo.lastCall?.productId, 'p1');
  });

  testWidgets('cashier sees history but no New Adjustment button', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester, role: UserRole.cashier);
    expect(find.text('Fresh Tomatoes'), findsOneWidget);
    expect(find.text('New Adjustment'), findsNothing);
  });

  test('role gate: canAdjustStockProvider matches rules roles', () {
    ProviderContainer containerFor(UserRole role) {
      final ProviderContainer c = ProviderContainer(
        overrides: <Override>[currentUserRoleProvider.overrideWithValue(role)],
      );
      addTearDown(c.dispose);
      return c;
    }

    expect(containerFor(UserRole.owner).read(canAdjustStockProvider), isTrue);
    expect(
      containerFor(UserRole.inventory_manager).read(canAdjustStockProvider),
      isTrue,
    );
    expect(
      containerFor(UserRole.cashier).read(canAdjustStockProvider),
      isFalse,
    );
    expect(containerFor(UserRole.staff).read(canAdjustStockProvider), isFalse);
  });
}
