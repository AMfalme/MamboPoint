import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/account_type.dart';
import '../../../models/app_user.dart';
import '../../../models/business.dart';
import '../../../models/business_membership.dart';
import '../../../models/user_role.dart';

/// Reads the MamboPoint documents that link Firebase Authentication to a
/// tenant: `users/{uid}` and `businesses/{businessId}`.
class UserRepository {
  UserRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _userRef(String uid) =>
      _firestore.collection(FirestorePaths.usersCollection).doc(uid);

  DocumentReference<Map<String, dynamic>> _businessRef(String businessId) =>
      _firestore
          .collection(FirestorePaths.businessesCollection)
          .doc(businessId);

  /// Watches the profile for [uid].
  ///
  /// Emits `null` when the authentication account has no profile document
  /// yet, which is how a brand new owner is detected (see the bootstrap
  /// sequence in `docs/FIRESTORE_DATA_MODEL.md`).
  Stream<AppUser?> watchUser(String uid) {
    return _userRef(uid)
        .snapshots()
        .map(
          (DocumentSnapshot<Map<String, dynamic>> doc) =>
              doc.exists ? AppUser.fromDocument(doc) : null,
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(error, stackTrace, context: 'UserRepository.watchUser');
          throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
        });
  }

  Future<AppUser?> getUser(String uid) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _userRef(uid)
          .get();
      if (!doc.exists) return null;
      return AppUser.fromDocument(doc);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'UserRepository.getUser');
      throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
    }
  }

  /// Creates the global profile for a newly registered [accountType].
  ///
  /// Idempotent and non-destructive: if a profile already exists it is
  /// left completely untouched (account type and primary business are
  /// immutable after creation), so a Google sign-in for a returning user
  /// can never clobber their stored profile.
  ///
  /// Both account types are created *without* a business. Business
  /// owners gain one in the business-creation step, which updates the
  /// primary-business mirror only after the rules have verified the new
  /// business's `ownerId`.
  Future<void> createUserProfile({
    required String uid,
    required String email,
    required String displayName,
    required AccountType accountType,
    required FieldValue serverTimestamp,
  }) async {
    final DocumentReference<Map<String, dynamic>> userDoc = _userRef(uid);

    // Never overwrite an existing profile: the account type chosen at
    // registration is permanent, and the primary business mirror is only
    // moved by the verified bootstrap/link steps.
    final DocumentSnapshot<Map<String, dynamic>> existing =
        await userDoc.get();
    if (existing.exists) return;

    final Map<String, dynamic> data = switch (accountType) {
      AccountType.customer => AppUser.newCustomerMap(
        uid: uid,
        email: email,
        displayName: displayName,
        serverTimestamp: serverTimestamp,
      ),
      AccountType.businessOwner => AppUser.newBusinessOwnerMap(
        uid: uid,
        email: email,
        displayName: displayName,
        serverTimestamp: serverTimestamp,
      ),
    };

    await userDoc.set(data);
  }

  /// Watches one membership document: `businesses/{businessId}/members/{uid}`.
  Stream<BusinessMembership?> watchMembership(String businessId, String uid) {
    return _firestore
        .collection(FirestorePaths.members(businessId))
        .doc(uid)
        .snapshots()
        .map((DocumentSnapshot<Map<String, dynamic>> doc) {
          if (!doc.exists) return null;
          return BusinessMembership.fromMap(
            businessId,
            doc.data() ?? const <String, dynamic>{},
          );
        })
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'UserRepository.watchMembership',
          );
          throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
        });
  }

  /// All active memberships for [uid] across every business.
  ///
  /// Uses a collection-group query on `members`, so the saved shape is
  /// exactly the per-business membership document. Inactive memberships
  /// are filtered out here and are also ignored by the security rules.
  Stream<List<BusinessMembership>> watchMemberships(String uid) {
    return _firestore
        .collectionGroup(FirestorePaths.membersCollection)
        .where('uid', isEqualTo: uid)
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snapshot) {
          return snapshot.docs
              .map(BusinessMembership.fromDocument)
              .where(
                (BusinessMembership membership) =>
                    membership.uid == uid && membership.grantsAccess,
              )
              .toList(growable: false);
        })
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'UserRepository.watchMemberships',
          );
          throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
        });
  }

  /// Links the profile's primary business after the owner bootstrap has
  /// created the business and the owner membership.
  ///
  /// Kept for callers that already hold a [UserRepository]; the business
  /// creation flow uses the same update via
  /// `BusinessCreationRepository.linkPrimaryBusiness`. The security rules
  /// only accept this when the caller is the verified owner of
  /// [businessId].
  Future<void> linkPrimaryBusiness({
    required String uid,
    required String businessId,
    required FieldValue serverTimestamp,
  }) async {
    await _userRef(uid).update({
      'businessId': businessId,
      'role': 'owner',
      'updatedAt': serverTimestamp,
    });
  }

  /// Creates the founding owner membership for a just-created business.
  ///
  /// The rules only accept this from the business's verified `ownerId`;
  /// see `BusinessCreationRepository` for the full bootstrap sequence.
  Future<void> createOwnerMembership({
    required String businessId,
    required String uid,
    required FieldValue serverTimestamp,
  }) async {
    await _firestore
        .collection(FirestorePaths.members(businessId))
        .doc(uid)
        .set(
          BusinessMembership.newOwnerMap(
            uid: uid,
            businessId: businessId,
            serverTimestamp: serverTimestamp,
          ),
        );
  }

  /// Updates the user's last login timestamp.
  Future<void> updateLastLogin(String uid, {required FieldValue serverTimestamp}) async {
    await _userRef(uid).update({
      'lastLoginAt': serverTimestamp,
    });
  }

  /// Updates a user's role and/or permissions.
  Future<void> updateUserRole({
    required String uid,
    UserRole? role,
    List<String>? permissions,
    required FieldValue serverTimestamp,
  }) async {
    final data = <String, dynamic>{};
    if (role != null) {
      data['role'] = role.value;
    }
    if (permissions != null) {
      data['permissions'] = permissions;
    }
    data['updatedAt'] = serverTimestamp;
    await _userRef(uid).update(data);
  }

  /// Updates user profile information (display name, email, active status).
  Future<void> updateUserProfile({
    required String uid,
    String? displayName,
    String? email,
    bool? isActive,
    required FieldValue serverTimestamp,
  }) async {
    final data = <String, dynamic>{'updatedAt': serverTimestamp};
    if (displayName != null) {
      data['displayName'] = displayName.trim();
    }
    if (email != null) {
      data['email'] = email.trim();
    }
    if (isActive != null) {
      data['isActive'] = isActive;
    }
    await _userRef(uid).update(data);
  }

  /// Watches the business document, used for the tenant name and currency.
  Stream<Business?> watchBusiness(String businessId) {
    return _businessRef(businessId)
        .snapshots()
        .map(
          (DocumentSnapshot<Map<String, dynamic>> doc) =>
              doc.exists ? Business.fromDocument(doc) : null,
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(error, stackTrace, context: 'UserRepository.watchBusiness');
          throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
        });
  }

  Future<Business?> getBusiness(String businessId) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _businessRef(
        businessId,
      ).get();
      if (!doc.exists) return null;
      return Business.fromDocument(doc);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'UserRepository.getBusiness');
      throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
    }
  }
}
