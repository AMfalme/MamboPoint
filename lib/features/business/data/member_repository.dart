import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/business_membership.dart';
import '../../../models/user_role.dart';

/// Result of a successful trusted provisioning call.
class ProvisionedEmployee {
  const ProvisionedEmployee({
    required this.uid,
    required this.email,
    required this.role,
    required this.isNewUser,
  });

  final String uid;
  final String email;
  final UserRole role;

  /// True when the callable created a brand-new Auth account (a
  /// password-reset email was generated for them server-side).
  final bool isNewUser;
}

/// Business member management: list/edit/deactivate/remove via
/// Firestore membership documents (rules-governed), and employee
/// provisioning via the trusted `provisionEmployee` callable.
///
/// Provisioning NEVER uses client-side `createUserWithEmailAndPassword`
/// (that would replace the owner's session). The callable is invoked
/// over its HTTPS endpoint with the caller's ID token — the same
/// protocol `cloud_functions` uses — so no new package is required.
/// The Admin SDK lives only in `functions/`.
class MemberRepository {
  MemberRepository(
    this._firestore,
    this._auth, {
    http.Client? httpClient,
    String? functionsBaseUrl,
  }) : _http = httpClient ?? http.Client(),
       _functionsBaseUrl = functionsBaseUrl;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final http.Client _http;
  final String? _functionsBaseUrl;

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

  /// Provisions (or attaches) an employee via the trusted callable.
  /// Endpoint: `https://us-central1-<project>.cloudfunctions.net/
  /// provisionEmployee` (standard callable protocol over HTTPS with
  /// the caller's ID token — no extra package needed). The callable
  /// verifies token + membership + role authority server-side.
  Future<ProvisionedEmployee> provisionEmployee({
    required String businessId,
    required String email,
    required String displayName,
    required UserRole role,
  }) async {
    final User? user = _auth.currentUser;
    if (user == null) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }
    final String? idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }
    final String base =
        _functionsBaseUrl ??
        'https://us-central1-mambo-point.cloudfunctions.net';
    final Uri uri = Uri.parse('$base/provisionEmployee');

    String step = 'step0:prepare';
    try {
      step = 'step1:callable-request';
      final http.Response response = await _http.post(
        uri,
        headers: <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode(<String, dynamic>{
          'data': <String, dynamic>{
            'businessId': businessId,
            'email': email.trim(),
            'displayName': displayName.trim(),
            'role': role.value,
          },
        }),
      );

      step = 'step2:callable-response';
      final dynamic decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final Map<String, dynamic>? errorMap = decoded is Map<String, dynamic>
            ? decoded['error'] as Map<String, dynamic>?
            : null;
        final String serverMessage =
            errorMap?['message']?.toString() ??
            'We could not add this employee. Please try again.';
        throw AppException(
          userMessage: serverMessage,
          technicalMessage:
              'provisionEmployee HTTP ${response.statusCode}: $serverMessage',
          code: errorMap?['status']?.toString() ?? 'provision-failed',
        );
      }
      final Map<String, dynamic> result =
          (decoded['result'] as Map<String, dynamic>?) ??
          const <String, dynamic>{};
      return ProvisionedEmployee(
        uid: result['uid']?.toString() ?? '',
        email: result['email']?.toString() ?? email.trim(),
        role: UserRole.tryParse(result['role']?.toString()) ?? role,
        isNewUser: result['isNewUser'] == true,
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
            'MemberRepository.provisionEmployee '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{'businessId': businessId},
      );
      throw mapError(
        error,
        fallbackMessage: 'We could not add this employee. Please try again.',
      );
    }
  }
}
