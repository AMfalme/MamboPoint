// Payment capture tests: SalePayment factories/validation, the sale
// document shape the rules pin, and the PaymentDialog widget contract
// (method switching, cash change, M-PESA code rules, cancel safety).
//
// Firestore/repo behaviour is covered by pos_checkout_test.dart; these
// tests pin the payment model + form. No backend is touched.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/features/cart/presentation/widgets/payment_dialog.dart';
import 'package:mambopoint/features/cart/providers/cart_provider.dart';
import 'package:mambopoint/features/sales/data/sale_models.dart';
import 'package:mambopoint/models/product.dart';

Product _product(String id, {double price = 120, int stock = 45}) => Product(
  id: id,
  name: 'Fresh Tomatoes',
  sku: 'TOM-001',
  unit: 'Kg',
  sellingPrice: price,
  purchasePrice: price / 2,
  stockQuantity: stock,
);

void main() {
  group('SalePayment.cash', () {
    test('records due/received and derives change', () {
      final SalePayment payment = SalePayment.cash(
        amountDue: 750,
        amountReceived: 1000,
      );
      expect(payment.method, PaymentMethod.cash);
      expect(payment.amountDue, 750);
      expect(payment.amountReceived, 1000);
      expect(payment.changeGiven, 250);
      expect(payment.status, PaymentStatus.completed);
      expect(payment.mpesaTransactionCode, isNull);
    });

    test('exact tender gives zero change', () {
      final SalePayment payment = SalePayment.cash(
        amountDue: 240,
        amountReceived: 240,
      );
      expect(payment.changeGiven, 0);
    });

    test('rejects insufficient cash', () {
      expect(
        () => SalePayment.cash(amountDue: 750, amountReceived: 500),
        throwsArgumentError,
      );
    });

    test('rejects zero received', () {
      expect(
        () => SalePayment.cash(amountDue: 750, amountReceived: 0),
        throwsArgumentError,
      );
    });

    test('rejects negative received', () {
      expect(
        () => SalePayment.cash(amountDue: 750, amountReceived: -100),
        throwsArgumentError,
      );
    });

    test('rejects non-positive due', () {
      expect(
        () => SalePayment.cash(amountDue: 0, amountReceived: 100),
        throwsArgumentError,
      );
      expect(
        () => SalePayment.cash(amountDue: -5, amountReceived: 100),
        throwsArgumentError,
      );
    });
  });

  group('SalePayment.mpesa', () {
    test('uppercases a valid code and records (not verified)', () {
      final SalePayment payment = SalePayment.mpesa(
        amountDue: 240,
        rawCode: 'qk7x2abc123',
      );
      expect(payment.method, PaymentMethod.mpesa);
      expect(payment.mpesaTransactionCode, 'QK7X2ABC123');
      expect(payment.amountDue, 240);
      expect(payment.amountReceived, 240);
      expect(payment.changeGiven, 0);
      expect(payment.status, PaymentStatus.recorded);
      expect(payment.status, isNot(PaymentStatus.completed));
    });

    test('trims whitespace before validating/storing', () {
      final SalePayment payment = SalePayment.mpesa(
        amountDue: 100,
        rawCode: '  qk7x2abc123 ',
      );
      expect(payment.mpesaTransactionCode, 'QK7X2ABC123');
    });

    test('rejects empty and whitespace-only codes', () {
      expect(
        () => SalePayment.mpesa(amountDue: 100, rawCode: ''),
        throwsArgumentError,
      );
      expect(
        () => SalePayment.mpesa(amountDue: 100, rawCode: '   '),
        throwsArgumentError,
      );
    });

    test('rejects too-short, too-long and non-alphanumeric codes', () {
      expect(
        () => SalePayment.mpesa(amountDue: 100, rawCode: 'AB12'),
        throwsArgumentError,
      );
      expect(
        () => SalePayment.mpesa(amountDue: 100, rawCode: 'A' * 33),
        throwsArgumentError,
      );
      expect(
        () => SalePayment.mpesa(amountDue: 100, rawCode: 'QK7X-ABC123'),
        throwsArgumentError,
      );
      expect(
        () => SalePayment.mpesa(amountDue: 100, rawCode: 'QK7X ABC123'),
        throwsArgumentError,
      );
    });

    test('normalize/isValid helpers agree with the factory', () {
      expect(SalePayment.normalizeMpesaCode('  ab1 '), 'AB1');
      expect(SalePayment.isValidMpesaCode('AB123'), isTrue);
      expect(SalePayment.isValidMpesaCode('AB12'), isFalse);
      expect(SalePayment.isValidMpesaCode(''), isFalse);
    });
  });

  group('sale document shape (firestore.rules isValidSale)', () {
    Sale cashSale() => Sale(
      id: 'sale-1',
      businessId: 'biz-1',
      items: const <SaleItem>[
        SaleItem(
          productId: 'p1',
          productName: 'Fresh Tomatoes',
          sku: 'TOM-001',
          unit: 'Kg',
          unitPrice: 120,
          quantity: 2,
        ),
      ],
      total: 240,
      itemCount: 1,
      totalQuantity: 2,
      soldBy: 'owner-1',
      payment: SalePayment.cash(amountDue: 240, amountReceived: 1000),
      currency: 'KES',
      createdAt: DateTime(2026, 12, 15, 10, 30),
    );

    test('cash sale writes exactly the rules-pinned key set', () {
      final Map<String, dynamic> map = cashSale().toMap();
      expect(map.keys.toSet(), <String>{
        'id',
        'businessId',
        'items',
        'total',
        'itemCount',
        'totalQuantity',
        'soldBy',
        'paymentMethod',
        'amountDue',
        'amountReceived',
        'changeGiven',
        'mpesaTransactionCode',
        'paymentStatus',
        'currency',
        'createdAt',
        'updatedAt',
        'createdBy',
      });
      expect(map['paymentMethod'], 'cash');
      expect(map['paymentStatus'], 'completed');
      expect(map['amountDue'], 240);
      expect(map['amountReceived'], 1000);
      expect(map['changeGiven'], 760);
      expect(map['mpesaTransactionCode'], isNull);
      expect(map['currency'], 'KES');
      expect(map['createdBy'], 'owner-1');
      // Revenue is the amount due, never the cash tendered.
      expect(map['total'], 240);
    });

    test('mpesa sale writes an uppercase code and recorded status', () {
      final Sale sale = Sale(
        id: 'sale-2',
        businessId: 'biz-1',
        items: cashSale().items,
        total: 240,
        itemCount: 1,
        totalQuantity: 2,
        soldBy: 'owner-1',
        payment: SalePayment.mpesa(amountDue: 240, rawCode: 'qk7x2abc123'),
      );
      final Map<String, dynamic> map = sale.toMap();
      expect(map['paymentMethod'], 'mpesa');
      expect(map['paymentStatus'], 'recorded');
      expect(map['mpesaTransactionCode'], 'QK7X2ABC123');
      expect(map['amountReceived'], 240);
      expect(map['changeGiven'], 0);
    });

    test('round-trips through fromMap (history-safe)', () {
      final Sale restored = Sale.fromMap('sale-1', cashSale().toMap());
      expect(restored.payment, cashSale().payment);
      expect(restored.currency, 'KES');
      expect(restored.items.single.lineTotal, 240);
    });

    test('legacy sales without payment fields still parse', () {
      final Sale legacy = Sale.fromMap('old-1', <String, dynamic>{
        'id': 'old-1',
        'businessId': 'biz-1',
        'items': <dynamic>[],
        'total': 50,
        'itemCount': 1,
        'totalQuantity': 1,
        'soldBy': 'owner-1',
      });
      expect(legacy.payment.method, PaymentMethod.cash);
      expect(legacy.payment.amountDue, 0);
      expect(legacy.currency, 'KES');
    });

    test('audit timestamps serialize as Timestamps', () {
      final Map<String, dynamic> map = cashSale().toMap();
      expect(map['createdAt'], isA<Timestamp>());
      expect(map['updatedAt'], isA<Timestamp>());
    });
  });

  group('PaymentDialog', () {
    List<CartLine> cartLines() => <CartLine>[
      CartLine(product: _product('a1', price: 120), quantity: 2),
    ];

    SalePayment? captured;

    Future<void> pumpDialog(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    captured = await PaymentDialog.show(
                      context,
                      lines: cartLines(),
                      totalDue: 240,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('cash: live change, validation, confirm returns payment', (
      WidgetTester tester,
    ) async {
      await pumpDialog(tester);
      expect(find.text('Complete payment'), findsOneWidget);
      expect(find.text('Amount received'), findsOneWidget);

      // Insufficient cash is rejected and the dialog stays open.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount received'),
        '100',
      );
      await tester.pump();
      await tester.tap(find.text('Confirm payment'));
      await tester.pump();
      expect(find.text('Complete payment'), findsOneWidget);
      expect(find.textContaining('less than the amount due'), findsWidgets);

      // Enough cash shows live change 1000 - 240 = 760.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount received'),
        '1000',
      );
      await tester.pump();
      expect(find.textContaining('760'), findsWidgets);
      await tester.tap(find.text('Confirm payment'));
      await tester.pumpAndSettle();
      expect(find.text('Complete payment'), findsNothing);
    });

    testWidgets('cash: zero and negative amounts are rejected', (
      WidgetTester tester,
    ) async {
      await pumpDialog(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount received'),
        '0',
      );
      await tester.pump();
      await tester.tap(find.text('Confirm payment'));
      await tester.pump();
      expect(find.text('Complete payment'), findsOneWidget);
      expect(find.textContaining('greater than zero'), findsWidgets);
    });

    testWidgets('mpesa: method switch, code validation + normalization', (
      WidgetTester tester,
    ) async {
      await pumpDialog(tester);

      await tester.tap(find.text('M-PESA'));
      await tester.pumpAndSettle();
      expect(find.text('M-PESA confirmation code'), findsOneWidget);

      // Empty code rejected.
      await tester.tap(find.text('Confirm payment'));
      await tester.pump();
      expect(find.text('Complete payment'), findsOneWidget);
      expect(find.textContaining('confirmation code'), findsWidgets);

      // Lowercase code with surrounding whitespace is accepted and
      // the returned payment carries the normalized uppercase code.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'M-PESA confirmation code'),
        '  qk7x2abc123 ',
      );
      await tester.pump();
      await tester.tap(find.text('Confirm payment'));
      await tester.pumpAndSettle();
      expect(find.text('Complete payment'), findsNothing);
      expect(captured?.method, PaymentMethod.mpesa);
      expect(captured?.mpesaTransactionCode, 'QK7X2ABC123');
      expect(captured?.status, PaymentStatus.recorded);
      expect(captured?.amountDue, 240);
    });

    testWidgets('cancel closes without completing anything', (
      WidgetTester tester,
    ) async {
      await pumpDialog(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Complete payment'), findsNothing);
    });
  });
}
