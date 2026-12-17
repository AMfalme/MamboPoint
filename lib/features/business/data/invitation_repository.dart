import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/business_invitation.dart';
import '../../../models/business_membership.dart';
import '../../../models/user_role.dart';

/// Spark-safe employee invitations (no Cloud Functions): owner/admin
/// creates a pending invitation (email + non-privileged role) →
/// invitee signs in with that verified email → [acceptInvitation]
/// atomically marks it accepted and creates the membership (rules pin
/// both writes via getAfter; single-use, expiring, replay-safe).
class InvitationRepository {
  InvitationRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _invitesRef(String businessId) =>
      _firestore.collection(FirestorePaths.invitations(businessId));

  /// Roles an invitation may carry (rules enforce the same set).
  static const List<UserRole> invitableRoles = <UserRole>[
    UserRole.manager,
    UserRole.cashier,
    UserRole.inventory_manager,
    UserRole.staff,
  ];

  /// Creates a pending invitation (duplicate pending rejected first).
  Future<BusinessInvitation> createInvitation({
    required String businessId,
    required String email,
    required UserRole role,
    String? displayName,
    required String invitedByUid,
  }) async {
    final String normalizedEmail = BusinessInvitation.normalizeEmail(email);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizedEmail) ||
        normalizedEmail.length > 320) {
      throw const AppException(
        userMessage: 'Enter a valid email address.',
        code: 'invalid-invite-email',
      );
    }
    if (!invitableRoles.contains(role)) {
      throw const AppException(
        userMessage: 'Invitations cannot grant owner or admin roles.',
        code: 'invalid-invite-role',
      );
    }

    String step = 'step0:prepare';
    try {
      step = 'step1:duplicate-check';
      final QuerySnapshot<Map<String, dynamic>> dupes =
          await _invitesRef(businessId)
              .where('inviteeEmail', isEqualTo: normalizedEmail)
              .where('status', isEqualTo: InvitationStatus.pending.value)
              .limit(1)
              .get();
      if (dupes.docs.isNotEmpty) {
        throw const AppException(
          userMessage: 'This email already has a pending invitation. Revoke it first to re-invite.',
          code: 'duplicate-invitation',
        );
      }

      step = 'step2:create-invitation';
      final DocumentReference<Map<String, dynamic>> ref = _invitesRef(
        businessId,
      ).doc();
      final DateTime now = DateTime.now();
      final BusinessInvitation invitation = BusinessInvitation(
        id: ref.id,
        businessId: businessId,
        inviteeEmail: normalizedEmail,
        displayName: (displayName ?? '').trim().isEmpty
            ? null
            : displayName!.trim(),
        role: role,
        invitedBy: invitedByUid.trim(),
        createdAt: now,
        updatedAt: now,
        expiresAt: now.add(BusinessInvitation.ttl),
      );
      await ref.set(
        invitation.toCreateMap(serverTimestamp: FieldValue.serverTimestamp()),
      );
      return invitation;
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
            'InvitationRepository.createInvitation '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{'businessId': businessId},
      );
      throw mapError(
        error,
        fallbackMessage: 'We could not send this invitation. Please try again.',
      );
    }
  }

  /// All invitations for THIS business (manager UI). Members only.
  Stream<List<BusinessInvitation>> watchInvitations(String businessId) {
    return _invitesRef(businessId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> s) => s.docs
              .map(BusinessInvitation.fromDocument)
              .toList(growable: false),
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'InvitationRepository.watchInvitations',
          );
          throw mapError(
            error,
            fallbackMessage: 'We could not load invitations.',
          );
        });
  }

  /// Pending invitations for one business + email (acceptance lookup).
  Future<List<BusinessInvitation>> fetchPendingForEmail({
    required String businessId,
    required String email,
  }) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot =
        await _invitesRef(businessId)
            .where(
              'inviteeEmail',
              isEqualTo: BusinessInvitation.normalizeEmail(email),
            )
            .where('status', isEqualTo: InvitationStatus.pending.value)
            .get();
    return snapshot.docs.map(BusinessInvitation.fromDocument).toList();
  }

  /// ALL pending invitations addressed to [email], across businesses
  /// (collection-group query). Rules only return documents whose
  /// inviteeEmail equals the caller's verified email (or where the
  /// caller is a member), so this is safe for a brand-new invitee
  /// with no active business yet. Requires the deployed
  /// `(inviteeEmail, status)` collection-group index.
  Future<List<BusinessInvitation>> fetchPendingForMyEmail(String email) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _firestore
        .collectionGroup(FirestorePaths.invitationsCollection)
        .where(
          'inviteeEmail',
          isEqualTo: BusinessInvitation.normalizeEmail(email),
        )
        .where('status', isEqualTo: InvitationStatus.pending.value)
        .get();
    return snapshot.docs.map(BusinessInvitation.fromDocument).toList();
  }

  /// Revokes a pending invitation (manager action). Idempotent.
  Future<void> revokeInvitation({
    required String businessId,
    required String invitationId,
  }) async {
    final DocumentReference<Map<String, dynamic>> ref = _invitesRef(businessId)
        .doc(invitationId);
    final DocumentSnapshot<Map<String, dynamic>> doc = await ref.get();
    if (!doc.exists) return;
    final BusinessInvitation invitation = BusinessInvitation.fromDocument(doc);
    if (!invitation.isPending) return;
    await ref.set(
      invitation.toStatusMap(
        nextStatus: InvitationStatus.revoked,
        serverTimestamp: FieldValue.serverTimestamp(),
      ),
    );
  }

  /// Atomically accepts [invitation] for the signed-in [inviteeUid]
  /// whose verified email must match invitation.inviteeEmail (caller
  /// passes the auth email; rules re-check the token claim).
  ///
  /// One transaction: invitation pending→accepted + membership create.
  /// Replay-safe: a second attempt sees status != pending (or the
  /// membership already existing) and returns the existing membership
  /// without duplicating. Existing Auth users join additional
  /// businesses with no new account — only this membership is added.
  Future<BusinessMembership> acceptInvitation({
    required BusinessInvitation invitation,
    required String inviteeUid,
    required String inviteeEmail,
  }) async {
    if (BusinessInvitation.normalizeEmail(inviteeEmail) !=
        invitation.inviteeEmail) {
      throw const AppException(
        userMessage: 'This invitation was sent to a different email address.',
        code: 'invite-email-mismatch',
      );
    }
    final DocumentReference<Map<String, dynamic>> inviteRef = _invitesRef(
      invitation.businessId,
    ).doc(invitation.id);
    final DocumentReference<Map<String, dynamic>> memberRef = _firestore
        .collection(FirestorePaths.members(invitation.businessId))
        .doc(inviteeUid);

    String step = 'step0:prepare';
    try {
      return await _firestore.runTransaction<BusinessMembership>((
        Transaction transaction,
      ) async {
        step = 'step1:read-invitation-and-membership';
        final DocumentSnapshot<Map<String, dynamic>> inviteSnap =
            await transaction.get(inviteRef);
        if (!inviteSnap.exists) {
          throw const AppException(
            userMessage: 'This invitation no longer exists.',
            code: 'invite-not-found',
          );
        }
        final BusinessInvitation stored = BusinessInvitation.fromDocument(
          inviteSnap,
        );
        if (stored.status == InvitationStatus.accepted &&
            stored.acceptedByUid == inviteeUid) {
          // Idempotent retry of the same acceptance.
          final DocumentSnapshot<Map<String, dynamic>> existingMember =
              await transaction.get(memberRef);
          if (existingMember.exists) {
            return BusinessMembership.fromMap(
              invitation.businessId,
              existingMember.data() ?? const <String, dynamic>{},
            );
          }
        }
        if (!stored.isPending) {
          throw AppException(
            userMessage: stored.status == InvitationStatus.revoked
                ? 'This invitation was revoked.'
                : 'This invitation has already been used.',
            code: 'invite-not-pending',
          );
        }
        if (stored.isExpiredAt(DateTime.now())) {
          throw const AppException(
            userMessage: 'This invitation has expired. Ask the business owner to re-invite you.',
            code: 'invite-expired',
          );
        }

        step = 'step2:accept-and-join';
        transaction.set(
          inviteRef,
          stored.toStatusMap(
            nextStatus: InvitationStatus.accepted,
            acceptedByUid: inviteeUid,
            serverTimestamp: FieldValue.serverTimestamp(),
          ),
        );
        final Map<String, dynamic> memberMap = <String, dynamic>{
          'uid': inviteeUid,
          'role': stored.role.value,
          'isActive': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'inviteId': stored.id,
        };
        transaction.set(memberRef, memberMap);
        return BusinessMembership(
          uid: inviteeUid,
          businessId: invitation.businessId,
          role: stored.role,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
      });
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
            'InvitationRepository.acceptInvitation '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': invitation.businessId,
          'invitationId': invitation.id,
        },
      );
      throw mapError(
        error,
        fallbackMessage:
            'We could not accept this invitation. Please try again.',
      );
    }
  }
}
