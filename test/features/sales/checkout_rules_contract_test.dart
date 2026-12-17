// Drift guard: pins the Dart payloads to the Firestore rules'
// exact key sets (`data.keys().hasOnly([...])` in `firestore.rules`).
//
// (Doc lines below use `///` continuation; kept as plain comments.)
//
// Background: checkout broke in production because the client was
// deployed with the payment-aware sale shape while the *deployed*
// rules still carried the old 8-field hasOnly list - every sale was
// permission-denied. This test fails the build if either side drifts
// again: change a field in a model -> update the rules (and deploy
// them) in the same commit, and this test names the mismatch.
//
// It reads `firestore.rules` as text (no emulator, no installs) and
// compares against the maps the models actually serialize. It does
// NOT prove the server accepts the writes (that needs the emulator -
// see `checkout.rules.test.mjs` next to this file, runnable when the
// emulator is available) nor that the deployed rules match local
// (check with the Rules API release / `firebase deploy` output).

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/features/sales/data/sale_models.dart';
import 'package:mambopoint/models/business_invitation.dart';
import 'package:mambopoint/models/business_membership.dart';
import 'package:mambopoint/models/category.dart';
import 'package:mambopoint/models/product.dart';
import 'package:mambopoint/models/user_role.dart';

/// Extracts the string list inside `keys().hasOnly([ ... ])` following
/// [anchor] in the rules text. Returns null when not found (test fails
/// loudly rather than silently passing).
Set<String>? _hasOnlyKeysAfter(String rules, String anchor) {
  final int at = rules.indexOf(anchor);
  if (at < 0) return null;
  final int start = rules.indexOf('hasOnly([', at);
  if (start < 0) return null;
  final int end = rules.indexOf('])', start);
  if (end < 0) return null;
  final String body = rules.substring(start, end);
  return RegExp(r"'([A-Za-z]+)'")
      .allMatches(body)
      .map((Match m) => m.group(1)!)
      .toSet();
}

Sale _cashSale() => Sale(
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

void main() {
  late String rules;

  setUpAll(() {
    rules = File('firestore.rules').readAsStringSync();
  });

  group('sale payload vs isValidSale hasOnly', () {
    test('cash sale keys equal the rules key set exactly', () {
      final Set<String>? allowed = _hasOnlyKeysAfter(rules, 'isValidSale');
      expect(allowed, isNotNull, reason: 'isValidSale hasOnly not found');
      expect(_cashSale().toMap().keys.toSet(), allowed);
    });

    test('mpesa sale keys equal the rules key set exactly', () {
      final Sale sale = Sale(
        id: 'sale-2',
        businessId: 'biz-1',
        items: _cashSale().items,
        total: 240,
        itemCount: 1,
        totalQuantity: 2,
        soldBy: 'owner-1',
        payment: SalePayment.mpesa(amountDue: 240, rawCode: 'QK7X2ABC123'),
      );
      final Set<String>? allowed = _hasOnlyKeysAfter(rules, 'isValidSale');
      expect(sale.toMap().keys.toSet(), allowed);
    });

    test('sale item keys match the isValidSaleItem field set', () {
      const SaleItem item = SaleItem(
        productId: 'p1',
        productName: 'Fresh Tomatoes',
        sku: 'TOM-001',
        unit: 'Kg',
        unitPrice: 120,
        quantity: 2,
      );
      expect(item.toMap().keys.toSet(), <String>{
        'productId',
        'productName',
        'sku',
        'unit',
        'unitPrice',
        'quantity',
        'lineTotal',
      });
      expect(rules, contains('isValidSaleItem'));
      expect(rules, contains('lineTotal'));
    });
  });

  group('inventory movement payload vs isValidMovement hasOnly', () {
    test('keys equal; transaction stamps createdAt; delta negative', () {
      final Set<String>? allowed = _hasOnlyKeysAfter(rules, 'isValidMovement');
      expect(allowed, isNotNull);

      // Exactly what SaleRepository writes (toMap + server stamp).
      final Map<String, dynamic> written = InventoryMovement(
        id: 'mv-1',
        businessId: 'biz-1',
        productId: 'p1',
        saleId: 'sale-1',
        quantityDelta: -2,
        resultingStock: 43,
        reason: InventoryMovement.reasonSale,
        createdBy: 'owner-1',
      ).toMap()..['createdAt'] = FieldValue.serverTimestamp();

      expect(written.keys.toSet(), allowed);
      expect(written['createdAt'], isA<FieldValue>());
      expect(written['quantityDelta'], lessThan(0));
      expect(written['reason'], 'sale');
    });

    test('rules pin negative delta for sale movements', () {
      expect(rules, contains('data.quantityDelta < 0'));
    });
  });

  group('product stock-decrease semantics', () {
    test('rules keep the decrease-only guard and immutable fields', () {
      expect(rules, contains('isStockDecreaseOnly'));
      expect(rules, contains("unchanged('sellingPrice')"));
      expect(rules, contains("unchanged('sku')"));
      expect(
        rules,
        contains(
          'request.resource.data.stockQuantity < resource.data.stockQuantity',
        ),
      );
    });

    test('cashier views (transaction reads) but cannot manage', () {
      final int viewAt = rules.indexOf('function canViewProducts');
      final int manageAt = rules.indexOf('function canManageProducts');
      final int sellAt = rules.indexOf('function canSell');
      expect(viewAt, isNot(-1));
      expect(manageAt, isNot(-1));
      expect(sellAt, isNot(-1));

      final String viewBody = rules.substring(viewAt, manageAt);
      expect(viewBody, contains("'cashier'"));

      // canManageProducts must stay owner/admin/manager only.
      final String manageBody = rules.substring(manageAt, sellAt);
      expect(manageBody, isNot(contains("'cashier'")));
      expect(manageBody, isNot(contains("'staff'")));
    });
  });

  group('product payload vs isValidProduct (update path)', () {
    test('model writes every rules-validated field, no extras', () {
      final Product product = Product(
        id: 'p1',
        businessId: 'biz-1',
        ownerId: 'owner-1',
        name: 'Fresh Tomatoes',
        sku: 'TOM-001',
        sellingPrice: 120,
        purchasePrice: 60,
        stockQuantity: 43,
        isPublic: true,
      );
      final Map<String, dynamic> map = product.toMap();
      const Set<String> expected = <String>{
        'id',
        'businessId',
        'ownerId',
        'name',
        'nameLower',
        'nameTokens',
        'sku',
        'skuLower',
        'barcode',
        'categoryId',
        'categoryName',
        'description',
        'unit',
        'purchasePrice',
        'sellingPrice',
        'stockQuantity',
        'stockAdjustmentId',
        'lowStockThreshold',
        'imageUrl',
        'imagePublicId',
        'imageFormat',
        'imageWidth',
        'imageHeight',
        'imageResourceType',
        'isActive',
        'isPublic',
        'createdAt',
        'updatedAt',
        'createdBy',
        'updatedBy',
      };
      expect(map.keys.toSet(), expected);
      expect(map['nameLower'], (map['name'] as String).toLowerCase());
      expect(map['skuLower'], (map['sku'] as String).toLowerCase());
    });
  });

  group('category payload vs isValidCategory', () {
    test('create/update maps carry exactly the validated fields', () {
      final Category category = Category(
        id: 'c1',
        name: '  Vegetables ',
        description: ' Fresh ',
        createdAt: DateTime(2026, 1, 1),
        createdBy: 'owner-1',
      );
      // Constructor canonicalization the rules require.
      expect(category.name, 'Vegetables');
      expect(category.description, 'Fresh');

      final Map<String, dynamic> created = category.toCreateMap(
        uid: 'owner-1',
        documentId: 'c1',
        serverTimestamp: FieldValue.serverTimestamp(),
      );
      expect(created.keys.toSet(), <String>{
        'id',
        'name',
        'nameLower',
        'description',
        'isActive',
        'createdAt',
        'updatedAt',
        'createdBy',
        'updatedBy',
      });
      expect(created['nameLower'], 'vegetables');
      expect(created['createdAt'], isA<FieldValue>());

      final Map<String, dynamic> updated = category.toUpdateMap(
        uid: 'manager-1',
        serverTimestamp: FieldValue.serverTimestamp(),
      );
      expect(updated['createdBy'], 'owner-1'); // preserved, frozen
      expect(updated['updatedBy'], 'manager-1');
    });

    test('rules: managers write, hard delete denied, name validated', () {
      expect(rules, contains('function isValidCategory'));
      expect(rules, contains('canManageCategories(businessId)'));
      expect(
        rules,
        contains(
          "request.resource.data.nameLower == request.resource.data.name.lower()",
        ),
      );
      // Category delete must stay denied (deactivation only).
      final int catAt = rules.indexOf(
        'match /businesses/{businessId}/categories/',
      );
      final int nextMatch = rules.indexOf('\n    match /', catAt + 1);
      final String block = rules.substring(
        catAt,
        nextMatch < 0 ? rules.length : nextMatch,
      );
      expect(block, contains('allow delete: if false'));
    });
  });

  group('adjustment movement vs isValidMovement branches', () {
    test('adjustment shape carries the 14-key set and invariants', () {
      final InventoryMovement movement = InventoryMovement(
        id: 'adj-1',
        businessId: 'biz-1',
        productId: 'p1',
        saleId: '',
        quantityDelta: -3,
        resultingStock: 17,
        reason: InventoryMovement.reasonAdjustment,
        createdBy: 'owner-1',
        previousStock: 20,
        adjustmentType: AdjustmentType.correction,
        reasonCode: AdjustmentReason.physicalCount,
        notes: 'Counted',
        reference: 'sheet-1',
      );
      final Map<String, dynamic> map = movement.toMap()
        ..['createdAt'] = FieldValue.serverTimestamp();
      expect(map.keys.toSet(), <String>{
        'id',
        'businessId',
        'productId',
        'saleId',
        'quantityDelta',
        'resultingStock',
        'reason',
        'createdBy',
        'createdAt',
        'previousStock',
        'adjustmentType',
        'reasonCode',
        'notes',
        'reference',
      });
      expect(map['saleId'], isNull);
      expect(
        map['resultingStock'],
        (map['previousStock'] as int) + (map['quantityDelta'] as int),
      );
    });

    test('rules split sale vs adjustment creation by role + reason', () {
      expect(rules, contains('function canAdjustStock'));
      expect(rules, contains("'inventory_manager'"));
      expect(rules, contains("request.resource.data.reason == 'adjustment'"));
      expect(rules, contains("request.resource.data.reason == 'sale'"));
      // Cashiers must not adjust: canAdjustStock excludes cashier.
      final int adjustAt = rules.indexOf('function canAdjustStock');
      final String body = rules.substring(adjustAt, adjustAt + 320);
      expect(body, isNot(contains("'cashier'")));
      // getAfter pairing pins stock<->movement in both directions.
      expect(rules, contains('getAfter('));
      expect(rules, contains('stockAdjustmentId'));
    });

    test('member rules pin owner anchor + anti-escalation', () {
      expect(rules, contains('isBusinessOwnerMembership'));
      expect(rules, contains('keepsOwnerAccess'));
      expect(rules, contains('businessData(businessId).ownerId == uid()'));
    });

    test('invitation rules: lifecycle + existsAfter warning gone', () {
      expect(rules, contains('match /businesses/{businessId}/invitations/'));
      expect(rules, contains('function isValidInviteBase'));
      expect(rules, contains('function isInvitationAcceptance'));
      expect(rules, contains('existsAfter(movementPath)'));
      expect(rules, isNot(contains('getAfter(movementPath).exists()')));
      // Invitations can never be privileged.
      final int invAt = rules.indexOf('function isValidInviteBase');
      final String body = rules.substring(invAt, invAt + 900);
      expect(body, isNot(contains("'owner'")));
      expect(body, isNot(contains("'admin'")));
    });

    test('invitation + membership payloads match rules key sets', () {
      final DateTime now = DateTime(2026, 12, 15);
      final BusinessInvitation invite = BusinessInvitation(
        id: 'inv-1',
        businessId: 'biz-1',
        inviteeEmail: 'jane@example.com',
        role: UserRole.cashier,
        invitedBy: 'owner-1',
        createdAt: now,
        updatedAt: now,
        expiresAt: now.add(BusinessInvitation.ttl),
      );
      final Map<String, dynamic> inviteMap = invite.toCreateMap(
        serverTimestamp: FieldValue.serverTimestamp(),
      );
      expect(inviteMap.keys.toSet(), <String>{
        'id',
        'businessId',
        'inviteeEmail',
        'displayName',
        'role',
        'status',
        'invitedBy',
        'acceptedByUid',
        'createdAt',
        'updatedAt',
        'expiresAt',
      });

      final BusinessMembership member = BusinessMembership(
        uid: 'u1',
        businessId: 'biz-1',
        role: UserRole.cashier,
        createdAt: now,
        updatedAt: now,
        inviteId: 'inv-1',
      );
      expect(member.toMap().keys.toSet(), <String>{
        'uid',
        'role',
        'isActive',
        'createdAt',
        'updatedAt',
        'inviteId',
      });
      final BusinessMembership restored = BusinessMembership.fromMap(
        'biz-1',
        member.toMap(),
      );
      expect(restored.inviteId, 'inv-1');
    });
  });

  group('membership roles vs isValidMemberDoc', () {
    test('every assignable UserRole is accepted by the member rule', () {
      final int memberAt = rules.indexOf('function isValidMemberDoc');
      expect(memberAt, isNot(-1));
      final String body = rules.substring(memberAt, memberAt + 500);
      for (final UserRole role in <UserRole>[
        UserRole.owner,
        UserRole.admin,
        UserRole.manager,
        UserRole.cashier,
        UserRole.inventory_manager,
        UserRole.staff,
      ]) {
        expect(
          body,
          contains("'${role.value}'"),
          reason: 'member rule must accept ${role.value}',
        );
      }
      expect(body, isNot(contains("'customer'")));
      expect(body, isNot(contains("'super_admin'")));
    });
  });
}
