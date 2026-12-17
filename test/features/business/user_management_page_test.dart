// Widget tests for User Management.
//
// MemberRepository + InvitationRepository are faked in-memory
// (implements + noSuchMethod): records invitation creations (the
// Spark-safe flow - no Auth account creation, no callable), member
// updates/removals, and mirrors last-owner rejection. Covers
// list/search/filter, add-employee (invitation) dialog, deactivate
// protection, and manager-only actions. Invitee acceptance is
// covered by the drift guard + emulator spec.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/core/utils/error_mapper.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/business/data/invitation_repository.dart';
import 'package:mambopoint/features/business/data/member_repository.dart';
import 'package:mambopoint/features/business/presentation/user_management_page.dart';
import 'package:mambopoint/features/business/providers/business_providers.dart';
import 'package:mambopoint/models/business_invitation.dart';
import 'package:mambopoint/models/business_membership.dart';
import 'package:mambopoint/models/user_role.dart';

const String _biz = 'biz-1';
const String _ownerUid = 'owner-1';

class _FakeUser implements User {
  _FakeUser(this._uid, {this.email = 'owner@example.com'});
  final String _uid;
  @override
  final String email;
  @override
  String get uid => _uid;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeInvitationRepository implements InvitationRepository {
  _FakeInvitationRepository(this.invitations);
  final List<BusinessInvitation> invitations;
  ({String email, UserRole role})? lastInvite;
  int createCalls = 0;
  int acceptCalls = 0;

  @override
  Stream<List<BusinessInvitation>> watchInvitations(String businessId) =>
      Stream<List<BusinessInvitation>>.value(invitations);

  @override
  Future<BusinessInvitation> createInvitation({
    required String businessId,
    required String email,
    required UserRole role,
    String? displayName,
    required String invitedByUid,
  }) async {
    createCalls++;
    lastInvite = (email: email.trim().toLowerCase(), role: role);
    final BusinessInvitation invite = BusinessInvitation(
      id: 'inv-${invitations.length + 1}',
      businessId: businessId,
      inviteeEmail: email.trim().toLowerCase(),
      displayName: displayName,
      role: role,
      invitedBy: invitedByUid,
      createdAt: DateTime(2026, 12, 15),
      updatedAt: DateTime(2026, 12, 15),
      expiresAt: DateTime(2026, 12, 22),
    );
    invitations.insert(0, invite);
    return invite;
  }

  @override
  Future<List<BusinessInvitation>> fetchPendingForEmail({
    required String businessId,
    required String email,
  }) async => invitations
      .where(
        (BusinessInvitation i) =>
            i.businessId == businessId &&
            i.inviteeEmail == email.trim().toLowerCase() &&
            i.isPending,
      )
      .toList();

  @override
  Future<List<BusinessInvitation>> fetchPendingForMyEmail(String email) async =>
      invitations
          .where(
            (BusinessInvitation i) =>
                i.inviteeEmail == email.trim().toLowerCase() && i.isPending,
          )
          .toList();

  @override
  Future<void> revokeInvitation({
    required String businessId,
    required String invitationId,
  }) async {
    invitations.removeWhere((BusinessInvitation i) => i.id == invitationId);
  }

  @override
  Future<BusinessMembership> acceptInvitation({
    required BusinessInvitation invitation,
    required String inviteeUid,
    required String inviteeEmail,
  }) async {
    acceptCalls++;
    return BusinessMembership(
      uid: inviteeUid,
      businessId: invitation.businessId,
      role: invitation.role,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeMemberRepository implements MemberRepository {
  _FakeMemberRepository(this.members);
  final List<BusinessMembership> members;
  int updateCalls = 0;
  int removeCalls = 0;

  @override
  Stream<List<BusinessMembership>> watchMembers(String businessId) =>
      Stream<List<BusinessMembership>>.value(members);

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
  late _FakeInvitationRepository inviteRepo;

  setUp(() {
    repo = _FakeMemberRepository(<BusinessMembership>[
      _member(_ownerUid, UserRole.owner),
      _member('cashier-1', UserRole.cashier),
      _member('stash-1', UserRole.staff, active: false),
    ]);
    inviteRepo = _FakeInvitationRepository(<BusinessInvitation>[]);
  });

  List<Override> overridesFor({UserRole role = UserRole.owner}) => <Override>[
    memberRepositoryProvider.overrideWithValue(repo),
    invitationRepositoryProvider.overrideWithValue(inviteRepo),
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
    tester.view.physicalSize = const Size(1400, 1400);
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

  // Default finders already skip offstage widgets; scrolling the
  // viewport size up (1400px) keeps all rows hittable. This helper is
  // retained as documentation of that intent.
  Finder onstage(Finder finder) => finder;

  testWidgets('lists members with role + status chips; search filters', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(onstage(find.text('Owner')), findsWidgets);
    expect(onstage(find.text('Cashier')), findsWidgets);
    expect(onstage(find.text('Inactive')), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'cashier-1');
    await tester.pump();
    expect(onstage(find.text('Cashier')), findsWidgets);
    expect(onstage(find.text('Owner')), findsNothing);
  });

  testWidgets('add employee creates an invitation (Spark-safe)', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.text('Add Employee').first);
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

    expect(inviteRepo.createCalls, 1);
    expect(inviteRepo.lastInvite?.email, 'jane@example.com');
    expect(inviteRepo.lastInvite?.role, UserRole.cashier);
    // Success copy must NOT claim an email was sent (Spark: none is).
    expect(find.textContaining('password-reset email was sent'), findsNothing);
    expect(find.textContaining('Invitation created'), findsWidgets);
  });

  testWidgets('deactivate via membership update; last owner protected', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    // Deactivate the (only) owner row -> repository rejects last-owner.
    final Finder deactivate = find.byTooltip('Deactivate').first;
    await tester.ensureVisible(deactivate);
    await tester.pump();
    await tester.tap(deactivate);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Deactivate').last);
    await tester.pump();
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
