import 'dart:async' show unawaited;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/account_type.dart';
import '../../../models/app_user.dart';
import '../../../models/business.dart';
import '../../../models/business_membership.dart';
import '../../../models/user_role.dart';
import '../../business/providers/business_providers.dart';
import '../data/user_repository.dart';

final Provider<UserRepository> userRepositoryProvider =
    Provider<UserRepository>(
      (ref) => UserRepository(ref.watch(firestoreProvider)),
    );

/// uid:business pairs already attempted for the membership repair in
/// this app run (see the repair trigger in [currentMembershipsProvider]).
final Set<String> _membershipRepairAttempts = <String>{};

/// Repairs a half-completed owner bootstrap: when a business owner has a
/// primary business on their profile but no membership document for it
/// (e.g. onboarding ran before the membership step existed, or step 2 of
/// business creation was interrupted), this (re)creates the founding
/// owner membership via the rules-verified owner-bootstrap path.
///
/// Security: the rules only accept this write when the caller is the
/// business document's `ownerId` (`isOwnerBootstrap`), so it cannot grant
/// privileges on a business the caller does not own. Customers and
/// non-owners are no-ops client-side, and the rules deny them
/// server-side regardless. The underlying repository read+create is
/// idempotent, so calling this when the membership already exists is a
/// no-op beyond one existence read.
///
/// Returns `true` when the membership is ensured (created or present).
final Provider<Future<bool> Function(String businessId, String uid)>
ensureOwnerMembershipProvider =
    Provider<Future<bool> Function(String businessId, String uid)>(
      (ref) => (String businessId, String uid) async {
        if (businessId.isEmpty || uid.isEmpty) return false;
        try {
          await ref
              .read(businessRepositoryProvider)
              .ensureOwnerMembership(businessId: businessId, uid: uid);
          return true;
        } catch (error, stackTrace) {
          // Best-effort repair: a failure here (offline, rules, not the
          // owner) must not break session resolution — the profile
          // fallback in `roleFor` still authorises the verified owner.
          logError(
            error,
            stackTrace,
            context: 'ensureOwnerMembershipProvider [repair]',
          );
          return false;
        }
      },
    );

/// MamboPoint profile of the signed-in user.
///
/// Emits `null` when signed out, and also when the account exists but has no
/// profile document yet.
final StreamProvider<AppUser?> currentUserProfileProvider =
    StreamProvider<AppUser?>((ref) {
      final User? user = ref.watch(authStateChangesProvider).value;
      if (user == null) return Stream<AppUser?>.value(null);
      return ref.watch(userRepositoryProvider).watchUser(user.uid);
    });

/// Every active business membership of the signed-in user.
///
/// This is the multi-tenant heart of the session: a user can belong to
/// many businesses, with a different role in each. Membership documents
/// are authoritative for per-business roles (matching `firestore.rules`);
/// the profile's `businessId`/`role` pair is only a primary fallback.
final StreamProvider<List<BusinessMembership>> currentMembershipsProvider =
    StreamProvider<List<BusinessMembership>>((ref) {
      final User? user = ref.watch(authStateChangesProvider).value;
      if (user == null) {
        return Stream<List<BusinessMembership>>.value(
          const <BusinessMembership>[],
        );
      }

      // Repair trigger (see `ensureOwnerMembershipProvider`): a business
      // owner whose profile names a primary business but who has no
      // membership for it gets the founding membership recreated via the
      // rules-verified owner-bootstrap write. Fire-and-forget: the
      // memberships stream below picks the new document up when it
      // arrives, and any failure is logged best-effort inside the
      // provider (the profile fallback still authorises the owner).
      final AppUser? profile = ref.watch(currentUserProfileProvider).value;
      if (profile != null &&
          profile.accountType == AccountType.businessOwner &&
          profile.businessId.isNotEmpty &&
          profile.role == UserRole.owner) {
        // One-shot async check (NOT watching this provider — that would
        // be a dependency cycle): read the first memberships emission
        // directly and repair only if the primary business is missing.
        // Guarded to one attempt per uid+business per app run so
        // profile-stream emissions don't spam Firestore reads.
        final String repairKey = '${user.uid}:${profile.businessId}';
        if (!_membershipRepairAttempts.contains(repairKey)) {
          _membershipRepairAttempts.add(repairKey);
          unawaited(() async {
            try {
              final List<BusinessMembership> memberships = await ref
                  .read(userRepositoryProvider)
                  .watchMemberships(user.uid)
                  .first;
              final bool hasPrimary = memberships.any(
                (BusinessMembership m) =>
                    m.businessId == profile.businessId && m.grantsAccess,
              );
              if (!hasPrimary) {
                await ref.read(ensureOwnerMembershipProvider)(
                  profile.businessId,
                  user.uid,
                );
              }
            } catch (error, stackTrace) {
              logError(
                error,
                stackTrace,
                context: 'currentMembershipsProvider [repair-check]',
              );
            }
          }());
        }
      }

      return ref.watch(userRepositoryProvider).watchMemberships(user.uid);
    });

/// The membership for the currently selected business, if any.
class SelectedBusinessNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  /// Selects [businessId] as the active business (future switcher UI).
  void select(String? businessId) => state = businessId;

  /// Clears the selection (e.g. on sign-out).
  void clear() => state = null;
}

/// Explicitly selected business id; `null` means "use the default".
///
/// The default is the profile's primary business, then the first
/// membership. No switcher UI exists yet — this provider is the seam a
/// future switcher will drive.
final NotifierProvider<SelectedBusinessNotifier, String?>
selectedBusinessIdProvider =
    NotifierProvider<SelectedBusinessNotifier, String?>(
      SelectedBusinessNotifier.new,
    );

/// Resolves the membership that should drive the session, or `null` when
/// the user has no membership for the selected/primary business yet
/// (customers, brand-new owners, signed out).
BusinessMembership? resolveActiveMembership(
  List<BusinessMembership> memberships,
  String? selectedBusinessId,
  String? primaryBusinessId,
) {
  BusinessMembership? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final BusinessMembership membership in memberships) {
      if (membership.businessId == id && membership.grantsAccess) {
        return membership;
      }
    }
    return null;
  }

  final BusinessMembership? selected = byId(selectedBusinessId);
  if (selected != null) return selected;

  final BusinessMembership? primary = byId(primaryBusinessId);
  if (primary != null) return primary;

  for (final BusinessMembership membership in memberships) {
    if (membership.grantsAccess) return membership;
  }
  return null;
}

/// Business the signed-in user is currently operating in.
///
/// Resolution order: explicit selection → active membership for the
/// profile's primary business → first active membership → the legacy
/// primary `businessId` on the profile (pre-membership users).
///
/// Null while loading, when signed out, for customers, and for business
/// owners who have not created a business yet.
final Provider<String?> currentBusinessIdProvider = Provider<String?>((ref) {
  final AppUser? profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null) return null;

  final List<BusinessMembership> memberships =
      ref.watch(currentMembershipsProvider).value ??
      const <BusinessMembership>[];
  final String? selected = ref.watch(selectedBusinessIdProvider);

  final BusinessMembership? active = resolveActiveMembership(
    memberships,
    selected,
    profile.businessId,
  );
  if (active != null) return active.businessId;

  // Legacy fallback: profiles written before memberships existed.
  final String primary = profile.businessId;
  return primary.isEmpty ? null : primary;
});

/// The signed-in user's role *in the currently selected business*.
///
/// Membership wins over the profile mirror, mirroring `roleFor` in
/// `firestore.rules`. Read from one place so permission checks are never
/// duplicated inside widgets (spec section 23).
final Provider<UserRole?> currentUserRoleProvider = Provider<UserRole?>((ref) {
  final AppUser? profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null) return null;

  final String? businessId = ref.watch(currentBusinessIdProvider);
  if (businessId == null) return null;

  final List<BusinessMembership> memberships =
      ref.watch(currentMembershipsProvider).value ??
      const <BusinessMembership>[];
  for (final BusinessMembership membership in memberships) {
    if (membership.businessId == businessId && membership.grantsAccess) {
      return membership.role;
    }
  }

  // Legacy fallback: only trust the profile mirror for its own business.
  return profile.businessId == businessId ? profile.role : null;
});

/// The signed-in user's account type (`null` while loading/signed out).
final Provider<AccountType?> currentAccountTypeProvider =
    Provider<AccountType?>(
      (ref) => ref.watch(currentUserProfileProvider).value?.accountType,
    );

/// Whether the signed-in user is a business owner (account-type based).
///
/// Note this is about *account type*, not current role: an owner who
/// also staffs another business is still a business owner.
final Provider<bool> isBusinessOwnerProvider = Provider<bool>(
  (ref) => ref.watch(currentAccountTypeProvider) == AccountType.businessOwner,
);

/// Whether a business owner still needs to create their first business.
///
/// True only for signed-in business owners with no active membership and
/// no primary business — the state that routes to the creation flow.
final Provider<bool> needsBusinessSetupProvider = Provider<bool>((ref) {
  if (!ref.watch(isBusinessOwnerProvider)) return false;
  if (ref.watch(currentBusinessIdProvider) != null) return false;
  final AppUser? profile = ref.watch(currentUserProfileProvider).value;
  return profile != null && profile.businessId.isEmpty;
});

/// The current tenant record, for the business name and currency.
final StreamProvider<Business?> currentBusinessProvider =
    StreamProvider<Business?>((ref) {
      final String? businessId = ref.watch(currentBusinessIdProvider);
      if (businessId == null || businessId.isEmpty) {
        return Stream<Business?>.value(null);
      }
      return ref.watch(userRepositoryProvider).watchBusiness(businessId);
    });

/// Uid of the signed-in Firebase user, or `null` when signed out.
///
/// Audit stamps (`createdBy`/`updatedBy`) must use the real uid: the
/// security rules require them to equal `request.auth.uid`.
final Provider<String?> currentUserIdProvider = Provider<String?>(
  (ref) => ref.watch(authStateChangesProvider).value?.uid,
);

/// Business id required by every tenant-scoped query.
///
/// Throws a user-safe [AppException] when there is no session, so dependent
/// providers surface a "please sign in" state instead of firing a query that
/// the security rules would reject.
final Provider<String> requireBusinessIdProvider = Provider<String>((ref) {
  final String? businessId = ref.watch(currentBusinessIdProvider);
  if (businessId == null || businessId.isEmpty) {
    throw const AppException(
      userMessage: 'Please sign in to manage your products.',
      technicalMessage: 'No businessId on the current user profile',
      code: 'no-session',
    );
  }
  return businessId;
});

/// Roles that may enter the private business area (the dashboard and the
/// POS/inventory pages behind it).
///
/// Customers are storefront shoppers only: they may be signed in, but they
/// have no business membership, so the dashboard must stay closed to them.
/// This mirrors the membership check enforced server-side by
/// `firestore.rules` (`roleFor(businessId)` must be non-null).
const Set<UserRole> businessUserRoles = <UserRole>{
  UserRole.owner,
  UserRole.super_admin,
  UserRole.admin,
  UserRole.manager,
  UserRole.cashier,
  UserRole.inventory_manager,
  UserRole.staff,
};

/// Whether [role] belongs to the private business area.
///
/// `null` (signed out, or the profile has not loaded yet) and
/// [UserRole.customer] are never authorised.
bool isBusinessUserRole(UserRole? role) =>
    role != null && businessUserRoles.contains(role);

/// Checks if the current user has the specified [permission].
final Provider<bool> hasPermissionProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  return user?.hasPermission('') ?? false;
});

/// Checks if the current user has any of the [allowedRoles].
final Provider<bool> hasAnyRoleProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  final allowedRoles = ref.watch(currentUserRoleProvider) ?? UserRole.customer;
  return user?.role?.value == allowedRoles.value ?? false;
});

/// List of roles allowed for a specific operation.
/// Final once the user is onboarded and their role is determined.
final List<String> allowedRoles = [];
