import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/dashboard/presentation/dashboard_page.dart';
import 'package:mambopoint/features/dashboard/providers/dashboard_providers.dart';
import 'package:mambopoint/features/sales/data/sale_models.dart';
import 'package:mambopoint/models/account_type.dart';
import 'package:mambopoint/models/app_user.dart';
import 'package:mambopoint/models/product.dart';
import 'package:mambopoint/models/user_role.dart';

void main() {
  testWidgets('dashboard renders without overflow across screen sizes', (
    tester,
  ) async {
    final products = <Product>[
      Product(
        id: 'p1',
        name: 'Fresh Milk',
        sku: 'M1',
        stockQuantity: 3,
        lowStockThreshold: 5,
      ),
      Product(
        id: 'p2',
        name: 'Bread',
        sku: 'B1',
        stockQuantity: 0,
        lowStockThreshold: 2,
      ),
      Product(
        id: 'p3',
        name: 'Sugar',
        sku: 'S1',
        stockQuantity: 20,
        lowStockThreshold: 5,
      ),
    ];

    final sale = Sale(
      id: 'SALE-1',
      businessId: 'b1',
      items: const [
        SaleItem(
          productId: 'p1',
          productName: 'Fresh Milk',
          sku: 'M1',
          unit: 'litre',
          unitPrice: 100,
          quantity: 2,
        ),
      ],
      total: 200,
      itemCount: 1,
      totalQuantity: 2,
      soldBy: 'Mary',
      payment: SalePayment.cash(amountDue: 200, amountReceived: 200),
    );

    final profile = AppUser(
      uid: 'u1',
      businessId: 'b1',
      role: UserRole.owner,
      accountType: AccountType.businessOwner,
      displayName: 'Mary Job',
      email: 'mary@example.com',
    );

    Widget buildApp() => ProviderScope(
      overrides: [
        watchProductsProvider.overrideWith((ref) => Stream.value(products)),
        todaySalesProvider.overrideWith((ref) => Stream.value(12500)),
        ordersTodayProvider.overrideWith((ref) => Stream.value(7)),
        estimatedProfitProvider.overrideWith((ref) => Stream.value(3200)),
        lowStockProvider.overrideWith(
          (ref) => Stream.value(<Product>[products[0], products[1]]),
        ),
        recentTransactionsProvider.overrideWith(
          (ref) => Stream.value(<Sale>[sale]),
        ),
        salesOverviewProvider.overrideWith(
          (ref) => Stream.value(<double>[100, 200, 150, 300, 250, 400, 500]),
        ),
        currentUserProfileProvider.overrideWith(
          (ref) => Stream.value(profile),
        ),
      ],
      child: const MaterialApp(home: DashboardPage()),
    );

    addTearDown(tester.view.reset);

    for (final size in <Size>[
      const Size(1200, 900),
      const Size(800, 1000),
      const Size(390, 844),
      const Size(320, 700),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'overflow at $size');
      expect(find.text('Good afternoon!'), findsOneWidget);
      expect(find.text("Today's sales"), findsOneWidget);
      expect(find.text('Recent transactions'), findsOneWidget);
      expect(find.text('Inventory alerts'), findsOneWidget);
      expect(find.text('Quick actions'), findsOneWidget);
      expect(find.text('Fresh Milk'), findsOneWidget);
      expect(find.text('Sugar'), findsOneWidget);
    }
  });
}
