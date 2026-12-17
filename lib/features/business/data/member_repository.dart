import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/business_membership.dart';
import '../../../models/user_role.dart';

/// Business member management: list/edit/deactivate/remove via
/// Firestore membership documents (rules-governed). Employee
/// onboarding is invitation-based (see InvitationRepository) — this
/// repository never creates Auth accounts, so no session is ever
/// replaced and no trusted backend is required (Spark-safe).
class MemberRepository {
  MemberRepository(this._firestore);

  final FirebaseFirestore _firestore;
  CollectionReference<Map<String, dynamic>> _membersRef(String businessId) =>
      _firestore.collection(FirestorePaths.members(businessId));

  /// Live member list for one business (includes inactive members so
  /// they can be reactivated; rules allow member reads).
  Stream<List<BusinessMembership>> watchMembers(String businessId) {
    return _membersRef(businessId)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(
                (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                    BusinessMembership.fromMap(businessId, doc.data()),
              )
              .toList(growable: false),
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(error, stackTrace, context: 'MemberRepository.watchMembers');
          throw mapError(
            error,
            fallbackMessage: 'We could not load employees.',
          );
        });
  }

  /// One-shot member list (for last-owner checks and tests).
  Future<List<BusinessMembership>> fetchMembers(String businessId) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _membersRef(
      businessId,
    ).get();
    return snapshot.docs
        .map(
          (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
              BusinessMembership.fromMap(businessId, doc.data()),
        )
        .toList(growable: false);
  }

  /// All active owners of a business (last-owner protection input).
  Future<List<BusinessMembership>> fetchActiveOwners(String businessId) async {
    final List<BusinessMembership> members = await fetchMembers(businessId);
    return members
        .where((BusinessMembership m) => m.role == UserRole.owner && m.isActive)
        .toList(growable: false);
  }

  /// Updates role and/or active flag. Last-owner protection is
  /// enforced here *and* by the rules guard: the final active owner
  /// can never be demoted/deactivated/removed.
  Future<void> updateMembership({
    required String businessId,
    required BusinessMembership membership,
    UserRole? role,
    bool? isActive,
  }) async {
    final UserRole nextRole = role ?? membership.role;
    final bool nextActive = isActive ?? membership.isActive;
    final bool losesOwnerAccess =
        membership.role == UserRole.owner &&
        membership.isActive &&
        !(nextRole == UserRole.owner && nextActive);

    String step = 'step0:prepare';
    try {
      if (losesOwnerAccess) {
        step = 'step1:last-owner-check';
        final List<BusinessMembership> owners = await fetchActiveOwners(
          businessId,
        );
        if (owners.length <= 1) {
          throw const AppException(
            userMessage: 'This is the last active owner. Assign another owner before changing this account.',
            code: 'last-owner',
          );
        }
      }
      step = 'step2:update-membership';
      await _membersRef(businessId)
          .doc(membership.uid)
          .set(
            membership.copyWith(role: nextRole, isActive: nextActive).toMap()
              ..['updatedAt'] = FieldValue.serverTimestamp(),
            SetOptions(merge: true),
          );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'MemberRepository.updateMembership '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'memberUid': membership.uid,
        },
      );
      throw mapError(
        error,
        fallbackMessage: 'We could not update this employee.',
      );
    }
  }

  /// Removes the membership in THIS business only. The global Auth
  /// account and other memberships are untouched; historical sales /
  /// movements keep their audit strings.
  Future<void> removeMember({
    required String businessId,
    required String memberUid,
  }) async {
    String step = 'step0:prepare';
    try {
      step = 'step1:read-membership';
      final DocumentSnapshot<Map<String, dynamic>> doc = await _membersRef(
        businessId,
      ).doc(memberUid).get();
      if (!doc.exists) return;
      final BusinessMembership membership = BusinessMembership.fromMap(
        businessId,
        doc.data() ?? const <String, dynamic>{},
      );
      if (membership.role == UserRole.owner && membership.isActive) {
        step = 'step2:last-owner-check';
        final List<BusinessMembership> owners = await fetchActiveOwners(
          businessId,
        );
        if (owners.length <= 1) {
          throw const AppException(
            userMessage: 'This is the last active owner and cannot be removed.',
            code: 'last-owner',
          );
        }
      }
      step = 'step3:delete-membership';
      await _membersRef(businessId).doc(memberUid).delete();
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'MemberRepository.removeMember '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'memberUid': memberUid,
        },
      );
      throw mapError(
        error,
        fallbackMessage: 'We could not remove this employee.',
      );
    }
  }
}
