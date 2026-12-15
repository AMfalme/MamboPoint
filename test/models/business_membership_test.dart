// Unit tests for BusinessMembership serialisation and session resolution.
//
// Memberships are the multi-tenant authority: one user, many businesses,
// potentially a different role in each. These tests pin the persisted
// shape the rules validate and the resolution order the session uses.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/models/business_membership.dart';
import 'package:mambopoint/models/user_role.dart';

void main() {
  group('serialisation', () {
    test('owner bootstrap map matches the rules member validator', () {
      final FieldValue ts = FieldValue.serverTimestamp();
      final Map<String, dynamic> map = BusinessMembership.newOwnerMap(
        uid: 'u1',
        businessId: 'biz-1',
        serverTimestamp: ts,
      );

      expect(map.keys, unorderedEquals(<String>[
        'uid',
        'role',
        'isActive',
        'createdAt',
        'updatedAt',
      ]));
      expect(map['uid'], 'u1');
      expect(map['role'], 'owner');
      expect(map['isActive'], isTrue);
      expect(map['createdAt'], isA<FieldValue>());
      expect(map['updatedAt'], isA<FieldValue>());
    });

    test('round trips through a Firestore map', () {
      const BusinessMembership membership = BusinessMembership(
        uid: 'u1',
        businessId: 'biz-1',
        role: UserRole.manager,
        isActive: true,
      );

      final BusinessMembership restored = BusinessMembership.fromMap(
        'biz-1',
        membership.toMap(),
      );

      expect(restored.uid, 'u1');
      expect(restored.businessId, 'biz-1');
      expect(restored.role, UserRole.manager);
      expect(restored.isActive, isTrue);
      expect(restored.grantsAccess, isTrue);
    });

    test('inactive memberships grant no access', () {
      final BusinessMembership membership = BusinessMembership.fromMap(
        'biz-1',
        <String, dynamic>{
          'uid': 'u1',
          'role': 'owner',
          'isActive': false,
        },
      );

      expect(membership.grantsAccess, isFalse);
    });

    test('unknown roles fall back to the least-privileged role', () {
      final BusinessMembership membership = BusinessMembership.fromMap(
        'biz-1',
        <String, dynamic>{
          'uid': 'u1',
          'role': 'superuser',
          'isActive': true,
        },
      );

      expect(membership.role, UserRole.staff);
    });
  });

  group('resolveActiveMembership', () {
    const BusinessMembership owned = BusinessMembership(
      uid: 'u1',
      businessId: 'biz-owned',
      role: UserRole.owner,
    );
    const BusinessMembership staffed = BusinessMembership(
      uid: 'u1',
      businessId: 'biz-other',
      role: UserRole.staff,
    );
    const BusinessMembership inactive = BusinessMembership(
      uid: 'u1',
      businessId: 'biz-inactive',
      role: UserRole.admin,
      isActive: false,
    );

    test('explicit selection wins over primary', () {
      final BusinessMembership? resolved = resolveActiveMembership(
        const <BusinessMembership>[owned, staffed],
        'biz-other',
        'biz-owned',
      );

      expect(resolved?.businessId, 'biz-other');
      expect(resolved?.role, UserRole.staff);
    });

    test('primary business wins over first membership', () {
      final BusinessMembership? resolved = resolveActiveMembership(
        const <BusinessMembership>[staffed, owned],
        null,
        'biz-owned',
      );

      expect(resolved?.businessId, 'biz-owned');
      expect(resolved?.role, UserRole.owner);
    });

    test('falls back to first active membership', () {
      final BusinessMembership? resolved = resolveActiveMembership(
        const <BusinessMembership>[staffed, owned],
        null,
        '',
      );

      expect(resolved?.businessId, 'biz-other');
    });

    test('inactive memberships are ignored', () {
      final BusinessMembership? resolved = resolveActiveMembership(
        const <BusinessMembership>[inactive, staffed],
        'biz-inactive',
        'biz-inactive',
      );

      expect(resolved?.businessId, 'biz-other');
    });

    test('no memberships resolves to null (customer / fresh owner)', () {
      expect(
        resolveActiveMembership(const <BusinessMembership>[], null, ''),
        isNull,
      );
      expect(
        resolveActiveMembership(
          const <BusinessMembership>[],
          'biz-x',
          'biz-y',
        ),
        isNull,
      );
    });

    test('a user can hold different roles in different businesses', () {
      const List<BusinessMembership> memberships = <BusinessMembership>[
        owned,
        staffed,
      ];

      expect(
        resolveActiveMembership(memberships, 'biz-owned', null)?.role,
        UserRole.owner,
      );
      expect(
        resolveActiveMembership(memberships, 'biz-other', null)?.role,
        UserRole.staff,
      );
    });
  });
}
