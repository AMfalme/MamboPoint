// Unit tests for AccountType and the account-type-aware profile maps.
//
// These pin the persisted values the Firestore rules validate:
// `accountType in ['customer', 'business_owner']` paired with
// `role: customer` (shoppers) or the least-privileged `staff`
// placeholder (owners before bootstrap).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/models/account_type.dart';
import 'package:mambopoint/models/app_user.dart';
import 'package:mambopoint/models/user_role.dart';

void main() {
  group('AccountType parsing', () {
    test('parses every persisted value', () {
      expect(AccountType.tryParse('customer'), AccountType.customer);
      expect(AccountType.tryParse('business_owner'), AccountType.businessOwner);
      expect(AccountType.tryParse(' BUSINESS_OWNER '), AccountType.businessOwner);
    });

    test('returns null for unknown or missing values', () {
      expect(AccountType.tryParse('owner'), isNull);
      expect(AccountType.tryParse(''), isNull);
      expect(AccountType.tryParse(null), isNull);
    });

    test('only business owners may create businesses', () {
      expect(AccountType.customer.canCreateBusiness, isFalse);
      expect(AccountType.businessOwner.canCreateBusiness, isTrue);
    });
  });

  group('profile maps match the security rules', () {
    final FieldValue ts = FieldValue.serverTimestamp();

    test('customer map: customer account type, no business, customer role', () {
      final Map<String, dynamic> map = AppUser.newCustomerMap(
        uid: 'u1',
        email: ' shopper@example.com ',
        displayName: ' Ada Shopper ',
        serverTimestamp: ts,
      );

      expect(map['accountType'], 'customer');
      expect(map['role'], 'customer');
      expect(map['businessId'], '');
      expect(map['email'], 'shopper@example.com');
      expect(map['displayName'], 'Ada Shopper');
      expect(map['isActive'], isTrue);
      expect(map['permissions'], isEmpty);
    });

    test('owner map: business_owner type, staff placeholder, no business', () {
      final Map<String, dynamic> map = AppUser.newBusinessOwnerMap(
        uid: 'u2',
        email: 'owner@shop.co.ke',
        displayName: 'Wanjiku Owner',
        serverTimestamp: ts,
      );

      expect(map['accountType'], 'business_owner');
      // Least-privileged placeholder only: the real owner role must never
      // be claimable before a verified business exists behind it.
      expect(map['role'], 'staff');
      expect(map['businessId'], '');
      expect(map['isActive'], isTrue);
    });

    test('business map carries the trading identity the rules require', () {
      final Map<String, dynamic> map = AppUser.newBusinessMap(
        businessId: 'biz-1',
        name: ' Mama Njoroge Groceries ',
        uid: 'u2',
        businessType: ' Grocery ',
        contactEmail: ' shop@groceries.co.ke ',
        contactPhone: ' +254700000000 ',
        address: ' Nairobi, KE ',
        serverTimestamp: ts,
      );

      expect(map['id'], 'biz-1');
      expect(map['name'], 'Mama Njoroge Groceries');
      expect(map['businessType'], 'Grocery');
      expect(map['contactEmail'], 'shop@groceries.co.ke');
      expect(map['contactPhone'], '+254700000000');
      expect(map['address'], 'Nairobi, KE');
      expect(map['ownerId'], 'u2');
      expect(map['createdBy'], 'u2');
      expect(map['currency'], 'KES');
      expect(map['isActive'], isTrue);
    });

    test('business map defaults address to empty when omitted', () {
      final Map<String, dynamic> map = AppUser.newBusinessMap(
        businessId: 'biz-2',
        name: 'Kiosk',
        uid: 'u2',
        businessType: 'Retail',
        contactEmail: 'a@b.co',
        contactPhone: '0700000000',
        serverTimestamp: ts,
      );

      expect(map['address'], '');
    });
  });

  group('legacy profile inference', () {
    test('missing accountType infers business owner for business roles', () {
      final AppUser user = AppUser.fromMap('u9', <String, dynamic>{
        'uid': 'u9',
        'businessId': 'biz-legacy',
        'role': 'manager',
        'email': 'legacy@shop.co.ke',
        'displayName': 'Legacy Manager',
        'isActive': true,
      });

      expect(user.accountType, AccountType.businessOwner);
      expect(user.isBusinessOwner, isTrue);
      expect(user.isCustomer, isFalse);
    });

    test('missing accountType infers customer for customer role', () {
      final AppUser user = AppUser.fromMap('u10', <String, dynamic>{
        'uid': 'u10',
        'businessId': '',
        'role': 'customer',
        'email': 'shopper@example.com',
        'displayName': 'Shopper',
        'isActive': true,
      });

      expect(user.accountType, AccountType.customer);
      expect(user.isCustomer, isTrue);
    });

    test('explicit accountType wins over inference', () {
      final AppUser user = AppUser.fromMap('u11', <String, dynamic>{
        'uid': 'u11',
        'accountType': 'business_owner',
        'businessId': '',
        'role': 'staff',
        'email': 'new@owner.co.ke',
        'displayName': 'New Owner',
        'isActive': true,
      });

      expect(user.accountType, AccountType.businessOwner);
      expect(user.role, UserRole.staff);
      expect(user.businessId, '');
    });

    test('unknown accountType falls back to role inference', () {
      final AppUser user = AppUser.fromMap('u12', <String, dynamic>{
        'uid': 'u12',
        'accountType': 'something-else',
        'businessId': 'biz-1',
        'role': 'admin',
        'email': 'a@b.co',
        'displayName': 'Admin',
        'isActive': true,
      });

      expect(user.accountType, AccountType.businessOwner);
    });

    test('toMap round-trips the account type', () {
      const AppUser user = AppUser(
        uid: 'u13',
        businessId: 'biz-1',
        role: UserRole.owner,
        accountType: AccountType.businessOwner,
        email: 'o@b.co',
        displayName: 'Owner',
      );

      final AppUser restored = AppUser.fromMap('u13', user.toMap());
      expect(restored, user);
      expect(restored.toMap()['accountType'], 'business_owner');
    });
  });
}
