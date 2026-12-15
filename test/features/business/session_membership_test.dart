// Provider-level tests for multi-tenant session resolution.
//
// Verifies, without any Firebase backend, that:
//  * a customer has no business and no business role (Shop-only access)
//  * a fresh business owner needs setup (no business yet)
//  * an owner with memberships resolves the selected business + role
//  * the same user can hold different roles in different businesses
//  * legacy profiles (no memberships) still resolve via the primary pair
//  * selecting another business re-scopes requireBusinessIdProvider
//
// Real Firestore isolation is enforced server-side by firestore.rules;
// these tests pin the client session logic that mirrors it.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/models/account_type.dart';
import 'package:mambopoint/models/app_user.dart';
import 'package:mambopoint/models/business_membership.dart';
import 'package:mambopoint/models/user_role.dart';

class _FakeUser implements User {
  _FakeUser(this._uid);

  final String _uid;

  @override
  String get uid => _uid;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// Preselected-business notifier used to seed the session in tests.
class _PreselectedBusinessNotifier extends SelectedBusinessNotifier {
  _PreselectedBusinessNotifier(this._initial);

  final String? _initial;

  @override
  String? build() => _initial;
}

ProviderContainer makeContainer({
  required AppUser profile,
  List<BusinessMembership> memberships = const <BusinessMembership>[],
  String? selectedBusinessId,
}) {
  final ProviderContainer container = ProviderContainer(
    overrides: [
      authStateChangesProvider.overrideWithValue(
        AsyncValue<User?>.data(_FakeUser(profile.uid)),
      ),
      currentUserProfileProvider.overrideWithValue(
        AsyncValue<AppUser?>.data(profile),
      ),
      currentMembershipsProvider.overrideWithValue(
        AsyncValue<List<BusinessMembership>>.data(memberships),
      ),
      if (selectedBusinessId != null)
        selectedBusinessIdProvider.overrideWith(
          () => _PreselectedBusinessNotifier(selectedBusinessId),
        ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> settle(ProviderContainer container) async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  test('customer: no business, customer role, never needs setup', () async {
    const AppUser customer = AppUser(
      uid: 'cust-1',
      businessId: '',
      role: UserRole.customer,
      accountType: AccountType.customer,
      email: 'shopper@example.com',
      displayName: 'Shopper',
    );

    final ProviderContainer container = makeContainer(profile: customer);
    await settle(container);

    expect(container.read(currentAccountTypeProvider), AccountType.customer);
    expect(container.read(isBusinessOwnerProvider), isFalse);
    expect(container.read(needsBusinessSetupProvider), isFalse);
    expect(container.read(currentBusinessIdProvider), isNull);
    expect(container.read(currentUserRoleProvider), isNull);
    expect(isBusinessUserRole(container.read(currentUserRoleProvider)), isFalse);
  });

  test('fresh owner: business-owner type, needs setup, no business', () async {
    const AppUser owner = AppUser(
      uid: 'own-1',
      businessId: '',
      role: UserRole.staff,
      accountType: AccountType.businessOwner,
      email: 'new@owner.co.ke',
      displayName: 'New Owner',
    );

    final ProviderContainer container = makeContainer(profile: owner);
    await settle(container);

    expect(container.read(isBusinessOwnerProvider), isTrue);
    // No business yet, so the private area stays closed until creation.
    expect(container.read(currentBusinessIdProvider), isNull);
    expect(container.read(currentUserRoleProvider), isNull);
    expect(container.read(needsBusinessSetupProvider), isTrue);
  });

  test('owner with memberships: primary resolves, setup complete', () async {
    const AppUser owner = AppUser(
      uid: 'own-2',
      businessId: 'biz-a',
      role: UserRole.owner,
      accountType: AccountType.businessOwner,
      email: 'o@b.co',
      displayName: 'Owner',
    );
    const List<BusinessMembership> memberships = <BusinessMembership>[
      BusinessMembership(
        uid: 'own-2',
        businessId: 'biz-a',
        role: UserRole.owner,
      ),
      BusinessMembership(
        uid: 'own-2',
        businessId: 'biz-b',
        role: UserRole.staff,
      ),
    ];

    final ProviderContainer container = makeContainer(
      profile: owner,
      memberships: memberships,
    );
    await settle(container);

    expect(container.read(needsBusinessSetupProvider), isFalse);
    expect(container.read(currentBusinessIdProvider), 'biz-a');
    expect(container.read(currentUserRoleProvider), UserRole.owner);
    expect(container.read(requireBusinessIdProvider), 'biz-a');
  });

  test('same user, different role per business via selection', () async {
    const AppUser owner = AppUser(
      uid: 'own-3',
      businessId: 'biz-a',
      role: UserRole.owner,
      accountType: AccountType.businessOwner,
      email: 'o@b.co',
      displayName: 'Owner',
    );
    const List<BusinessMembership> memberships = <BusinessMembership>[
      BusinessMembership(
        uid: 'own-3',
        businessId: 'biz-a',
        role: UserRole.owner,
      ),
      BusinessMembership(
        uid: 'own-3',
        businessId: 'biz-b',
        role: UserRole.manager,
      ),
    ];

    final ProviderContainer inA = makeContainer(
      profile: owner,
      memberships: memberships,
    );
    await settle(inA);
    expect(inA.read(currentBusinessIdProvider), 'biz-a');
    expect(inA.read(currentUserRoleProvider), UserRole.owner);

    final ProviderContainer inB = makeContainer(
      profile: owner,
      memberships: memberships,
      selectedBusinessId: 'biz-b',
    );
    await settle(inB);
    expect(inB.read(currentBusinessIdProvider), 'biz-b');
    expect(inB.read(currentUserRoleProvider), UserRole.manager);
    expect(inB.read(requireBusinessIdProvider), 'biz-b');
  });

  test('membership role wins over the profile mirror', () async {
    // Profile mirror says staff/'', but a real membership says owner.
    const AppUser profile = AppUser(
      uid: 'own-4',
      businessId: '',
      role: UserRole.staff,
      accountType: AccountType.businessOwner,
      email: 'o@b.co',
      displayName: 'Owner',
    );
    const List<BusinessMembership> memberships = <BusinessMembership>[
      BusinessMembership(
        uid: 'own-4',
        businessId: 'biz-a',
        role: UserRole.owner,
      ),
    ];

    final ProviderContainer container = makeContainer(
      profile: profile,
      memberships: memberships,
    );
    await settle(container);

    expect(container.read(currentBusinessIdProvider), 'biz-a');
    expect(container.read(currentUserRoleProvider), UserRole.owner);
    expect(container.read(needsBusinessSetupProvider), isFalse);
  });

  test('legacy profile without memberships resolves via primary pair', () async {
    const AppUser legacy = AppUser(
      uid: 'leg-1',
      businessId: 'biz-legacy',
      role: UserRole.manager,
      accountType: AccountType.businessOwner,
      email: 'l@b.co',
      displayName: 'Legacy',
    );

    final ProviderContainer container = makeContainer(profile: legacy);
    await settle(container);

    expect(container.read(currentBusinessIdProvider), 'biz-legacy');
    expect(container.read(currentUserRoleProvider), UserRole.manager);
    expect(container.read(requireBusinessIdProvider), 'biz-legacy');
  });

  test('inactive memberships grant nothing', () async {
    const AppUser profile = AppUser(
      uid: 'own-5',
      businessId: '',
      role: UserRole.staff,
      accountType: AccountType.businessOwner,
      email: 'o@b.co',
      displayName: 'Owner',
    );
    const List<BusinessMembership> memberships = <BusinessMembership>[
      BusinessMembership(
        uid: 'own-5',
        businessId: 'biz-x',
        role: UserRole.owner,
        isActive: false,
      ),
    ];

    final ProviderContainer container = makeContainer(
      profile: profile,
      memberships: memberships,
    );
    await settle(container);

    expect(container.read(currentBusinessIdProvider), isNull);
    expect(container.read(needsBusinessSetupProvider), isTrue);
  });

  test('selecting a business the user does not belong to falls back safely', () async {
    const AppUser owner = AppUser(
      uid: 'own-6',
      businessId: 'biz-a',
      role: UserRole.owner,
      accountType: AccountType.businessOwner,
      email: 'o@b.co',
      displayName: 'Owner',
    );
    const List<BusinessMembership> memberships = <BusinessMembership>[
      BusinessMembership(
        uid: 'own-6',
        businessId: 'biz-a',
        role: UserRole.owner,
      ),
    ];

    final ProviderContainer container = makeContainer(
      profile: owner,
      memberships: memberships,
      selectedBusinessId: 'biz-not-mine',
    );
    await settle(container);

    // A stale/forged selection can never widen access: resolution falls
    // back to the membership the user actually holds.
    expect(container.read(currentBusinessIdProvider), 'biz-a');
    expect(container.read(currentUserRoleProvider), UserRole.owner);
  });
}
