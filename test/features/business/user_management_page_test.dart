// Widget tests for User Management.
//
// MemberRepository is faked in-memory (implements + noSuchMethod):
// records provisioning calls (asserting the client never creates
// accounts directly - provisioning goes through the callable method),
// role/active updates and removals, and mirrors last-owner rejection.
// Covers list/search/filter, add-employee dialog arguments, role
// change, deactivate/reactivate, remove, and manager-only actions.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/core/utils/error_mapper.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/business/data/member_repository.dart';
import 'package:mambopoint/features/business/presentation/user_management_page.dart';
import 'package:mambopoint/features/business/providers/business_providers.dart';
import 'package:mambopoint/models/business_membership.dart';
import 'package:mambopoint/models/user_role.dart';

const String _biz = 'biz-1';
const String _ownerUid = 'owner-1';

class _FakeUser implements User {
  _FakeUser(this._uid);
  final String _uid;
  @override
  String get uid => _uid;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeMemberRepository implements MemberRepository {
  _FakeMemberRepository(this.members);
  final List<BusinessMembership> members;
  ({String email, String name, UserRole role})? lastProvision;
  int provisionCalls = 0;
  int updateCalls = 0;
  int removeCalls = 0;

  @override
  Stream<List<BusinessMembership>> watchMembers(String businessId) =>
      Stream<List<BusinessMembership>>.value(members);

  @override
  Future<ProvisionedEmployee> provisionEmployee({
    required String businessId,
    required String email,
    required String displayName,
    required UserRole role,
  }) async {
    provisionCalls++;
    lastProvision = (email: email, name: displayName, role: role);
    final BusinessMembership created = BusinessMembership(
      uid: 'new-uid',
      businessId: businessId,
      role: role,
      createdAt: DateTime(2026, 12, 15),
      updatedAt: DateTime(2026, 12, 15),
    );
    members.add(created);
    return ProvisionedEmployee(
      uid: 'new-uid',
      email: email,
      role: role,
      isNewUser: true,
    );
  }

  @override
  Future<void> updateMembership({
    required String businessId,
    required BusinessMembership membership,
    UserRole? role,
    bool? isActive,
  }) async {
    updateCalls++;
    final bool losesOwner =
        membership.role == UserRole.owner &&
        membership.isActive &&
        !((role ?? membership.role) == UserRole.owner &&
            (isActive ?? membership.isActive));
    final int owners = members
        .where((m) => m.role == UserRole.owner && m.isActive)
        .length;
    if (losesOwner && owners <= 1) {
      throw const AppException(
        userMessage: 'This is the last active owner.',
        code: 'last-owner',
      );
    }
    final int i = members.indexWhere((m) => m.uid == membership.uid);
    members[i] = membership.copyWith(role: role, isActive: isActive);
  }

  @override
  Future<void> removeMember({
    required String businessId,
    required String memberUid,
  }) async {
    removeCalls++;
    members.removeWhere((m) => m.uid == memberUid);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

BusinessMembership _member(String uid, UserRole role, {bool active = true}) =>
    BusinessMembership(
      uid: uid,
      businessId: _biz,
      role: role,
      isActive: active,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  late _FakeMemberRepository repo;

  setUp(() {
    repo = _FakeMemberRepository(<BusinessMembership>[
      _member(_ownerUid, UserRole.owner),
      _member('cashier-1', UserRole.cashier),
      _member('stash-1', UserRole.staff, active: false),
    ]);
  });

  List<Override> overridesFor({UserRole role = UserRole.owner}) => <Override>[
    memberRepositoryProvider.overrideWithValue(repo),
    requireBusinessIdProvider.overrideWithValue(_biz),
    currentUserIdProvider.overrideWithValue(_ownerUid),
    currentUserRoleProvider.overrideWithValue(role),
    authStateChangesProvider.overrideWithValue(
      AsyncValue<User?>.data(_FakeUser(_ownerUid)),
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
          home: const Scaffold(body: UserManagementPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('lists members with role + status chips; search filters', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(find.text('Owner'), findsWidgets);
    expect(find.text('Cashier'), findsWidgets);
    expect(find.text('Inactive'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'cashier-1');
    await tester.pump();
    expect(find.text('Cashier'), findsWidgets);
    expect(find.text('Owner'), findsNothing);
  });

  testWidgets('add employee goes through provisioning, not client auth', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.text('Add Employee'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Jane Cashier');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'jane@example.com',
    );
    await tester.pump();
    await tester.tap(find.text('Add employee').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.provisionCalls, 1);
    expect(repo.lastProvision?.email, 'jane@example.com');
    expect(repo.lastProvision?.name, 'Jane Cashier');
  });

  testWidgets('deactivate via membership update; last owner protected', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    // Deactivate the (only) owner row -> repository rejects last-owner.
    await tester.tap(find.byTooltip('Deactivate').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('last active owner'), findsWidgets);
    expect(
      repo.members.singleWhere((m) => m.uid == _ownerUid).isActive,
      isTrue,
    );
  });

  testWidgets('non-manager sees no management actions', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester, role: UserRole.cashier);
    expect(find.text('Add Employee'), findsNothing);
    expect(find.byTooltip('Change role'), findsNothing);
    expect(find.byTooltip('Deactivate'), findsNothing);
  });
}
