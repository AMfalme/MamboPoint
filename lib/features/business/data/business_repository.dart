import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/app_user.dart';
import '../../../models/business.dart';
import '../../../models/business_membership.dart';

/// Creates businesses and their founding owner membership.
///
/// Business creation is a *trusted bootstrap*, performed as three
/// sequential, individually rules-verified steps — deliberately not a
/// Firestore batch, because each step's rule depends on the previous
/// document already existing:
///
/// 1. Create `businesses/{businessId}` with a random server-generated
///    id, `ownerId == createdBy == uid`. The rules force both to equal
///    the caller, so a user can only ever create a business they own.
/// 2. Create `businesses/{businessId}/members/{uid}` with `role: owner`.
///    The rules only accept this when the just-created business's
///    `ownerId` is the caller ("owner bootstrap") — nobody can mint
///    themselves membership of someone else's business.
/// 3. Link the profile's primary business (`businessId`, `role: owner`
///    on `users/{uid}`). The rules only accept this when the caller is
///    the verified owner of that business.
///
/// Every step is idempotent, so a failure mid-flow can simply be
/// retried: re-running continues from whatever already exists.
class BusinessCreationRepository {
  BusinessCreationRepository(this._firestore);

  final FirebaseFirestore _firestore;

  /// Creates a business owned by [uid] and returns its generated id.
  ///
  /// [businessType], [contactEmail] and [contactPhone] are collected by
  /// the creation form; [address] is optional. Currency is fixed at
  /// [Business.defaultCurrency] for launch.
  Future<String> createBusinessForOwner({
    required String uid,
    required String name,
    required String businessType,
    required String contactEmail,
    required String contactPhone,
    String? address,
  }) async {
    // DIAGNOSTIC (bootstrap): step names are logged on failure so a
    // permission-denied can be attributed to the exact operation.
    // Safe to keep: only operation names + Firebase codes are logged.
    // Declared before the try block so the catch block can read it.
    String step = 'step1:create-business';

    try {
      final FieldValue now = FieldValue.serverTimestamp();

      // Step 1 — the business document (random unique id).
      final DocumentReference<Map<String, dynamic>> businessRef =
          _firestore.collection(FirestorePaths.businessesCollection).doc();
      final String businessId = businessRef.id;

      await businessRef.set(
        AppUser.newBusinessMap(
          businessId: businessId,
          name: name,
          uid: uid,
          businessType: businessType,
          contactEmail: contactEmail,
          contactPhone: contactPhone,
          address: address,
          serverTimestamp: now,
        ),
      );

      // Step 2 — the founding owner membership.
      step = 'step2:ensure-owner-membership';
      await _ensureOwnerMembership(
        businessId: businessId,
        uid: uid,
        serverTimestamp: now,
      );

      // Step 3 — link the primary-business mirror on the profile.
      step = 'step3:link-primary-business';
      await linkPrimaryBusiness(
        uid: uid,
        businessId: businessId,
        serverTimestamp: now,
      );

      return businessId;
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      // DIAGNOSTIC (bootstrap): `step` is assigned inline above; the
      // Firebase code (e.g. permission-denied) is included when present.
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'BusinessCreationRepository.createBusinessForOwner '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
      );
      throw mapError(
        error,
        fallbackMessage: "We couldn't create your business. Please try again.",
      );
    }
  }

  /// Ensures the owner membership exists (step 2, also used to repair a
  /// half-completed bootstrap). No-ops when it already exists.
  Future<void> ensureOwnerMembership({
    required String businessId,
    required String uid,
  }) => _ensureOwnerMembership(
    businessId: businessId,
    uid: uid,
    serverTimestamp: FieldValue.serverTimestamp(),
  );

  Future<void> _ensureOwnerMembership({
    required String businessId,
    required String uid,
    required FieldValue serverTimestamp,
  }) async {
    final DocumentReference<Map<String, dynamic>> memberRef = _firestore
        .collection(FirestorePaths.members(businessId))
        .doc(uid);

    final DocumentSnapshot<Map<String, dynamic>> existing =
        await memberRef.get();
    if (existing.exists) return;

    await memberRef.set(
      BusinessMembership.newOwnerMap(
        uid: uid,
        businessId: businessId,
        serverTimestamp: serverTimestamp,
      ),
    );
  }

  /// Links [businessId] as the user's primary business (step 3).
  ///
  /// The rules verify ownership before accepting this update, so the
  /// client cannot use it to attach itself to someone else's business.
  Future<void> linkPrimaryBusiness({
    required String uid,
    required String businessId,
    required FieldValue serverTimestamp,
  }) async {
    await _firestore.collection(FirestorePaths.usersCollection).doc(uid).update(
      <String, dynamic>{
        'businessId': businessId,
        'role': 'owner',
        'updatedAt': serverTimestamp,
      },
    );
  }

  /// Watches a single business document (tenant name/currency/header).
  Stream<Business?> watchBusiness(String businessId) {
    return _firestore
        .collection(FirestorePaths.businessesCollection)
        .doc(businessId)
        .snapshots()
        .map(
          (DocumentSnapshot<Map<String, dynamic>> doc) =>
              doc.exists ? Business.fromDocument(doc) : null,
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'BusinessCreationRepository.watchBusiness',
          );
          throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
        });
  }
}
