import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/firestore_converters.dart';
import 'user_role.dart';

/// A user's membership of one business.
///
/// Document: `businesses/{businessId}/members/{uid}`
///
/// Memberships are the authoritative source for a user's role *within a
/// business*: the same user can be `owner` of one business and `staff`
/// of another. `firestore.rules` resolves the caller's role from this
/// document first (see `roleFor` there), falling back to the primary
/// `businessId`/`role` pair on the global profile for legacy users.
class BusinessMembership {
  const BusinessMembership({
    required this.uid,
    required this.businessId,
    required this.role,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  final String uid;
  final String businessId;

  /// Role within this business only — see [UserRole].
  final UserRole role;

  /// Inactive memberships grant nothing: the security rules ignore them,
  /// and so does session resolution.
  final bool isActive;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Whether this membership currently grants access.
  bool get grantsAccess => isActive;

  factory BusinessMembership.fromMap(
    String businessId,
    Map<String, dynamic> map,
  ) =>
      BusinessMembership(
        uid: stringOrEmpty(map['uid']),
        businessId: businessId,
        role: UserRole.parseOrLeastPrivileged(map['role'] as String?),
        isActive: boolFrom(map['isActive'], fallback: true),
        createdAt: dateTimeFromFirestore(map['createdAt']),
        updatedAt: dateTimeFromFirestore(map['updatedAt']),
      );

  factory BusinessMembership.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    // The parent document id is the business id for
    // `businesses/{businessId}/members/{uid}` paths. Collection-group
    // queries surface the document path, so recover it from the reference.
    final String businessId = doc.reference.parent.parent?.id ?? '';
    return BusinessMembership.fromMap(
      businessId,
      doc.data() ?? const <String, dynamic>{},
    );
  }

  /// Payload written when the business owner bootstraps their membership.
  ///
  /// Role is always the literal `owner`: the security rules only accept
  /// this from a caller verified as the business's `ownerId`.
  static Map<String, dynamic> newOwnerMap({
    required String uid,
    required String businessId,
    required FieldValue serverTimestamp,
  }) =>
      <String, dynamic>{
        'uid': uid,
        'role': UserRole.owner.value,
        'isActive': true,
        'createdAt': serverTimestamp,
        'updatedAt': serverTimestamp,
      };

  Map<String, dynamic> toMap() => <String, dynamic>{
    'uid': uid,
    'role': role.value,
    'isActive': isActive,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(updatedAt),
  };

  BusinessMembership copyWith({
    UserRole? role,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => BusinessMembership(
    uid: uid,
    businessId: businessId,
    role: role ?? this.role,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BusinessMembership &&
          other.uid == uid &&
          other.businessId == businessId &&
          other.role == role &&
          other.isActive == isActive &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(uid, businessId, role, isActive, createdAt, updatedAt);

  @override
  String toString() =>
      'BusinessMembership(uid: $uid, businessId: $businessId, '
      'role: ${role.value}, isActive: $isActive)';
}
