import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/firestore_converters.dart';
import 'user_role.dart';

/// Lifecycle of a business invitation.
enum InvitationStatus {
  pending('pending'),
  accepted('accepted'),
  revoked('revoked');

  const InvitationStatus(this.value);

  final String value;

  static InvitationStatus? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final InvitationStatus status in InvitationStatus.values) {
      if (status.value == needle) return status;
    }
    return null;
  }
}

/// A business-scoped employee invitation.
///
/// Document: `businesses/{businessId}/invitations/{invitationId}`
///
/// Spark-safe onboarding (no Cloud Functions): an owner/admin creates a
/// `pending` invitation for an email + non-privileged role. The invitee
/// signs in (or registers) with that exact email, then accepts — the
/// acceptance transaction flips this document to `accepted` and creates
/// their membership atomically (rules pin both sides via getAfter).
/// Invitations expire after [ttl] and are single-use.
class BusinessInvitation {
  const BusinessInvitation({
    required this.id,
    required this.businessId,
    required this.inviteeEmail,
    required this.role,
    required this.invitedBy,
    required this.createdAt,
    required this.updatedAt,
    required this.expiresAt,
    this.displayName,
    this.status = InvitationStatus.pending,
    this.acceptedByUid,
  });

  /// Default invitation lifetime.
  static const Duration ttl = Duration(days: 7);

  final String id;
  final String businessId;

  /// Invitee email, stored trimmed + lowercased (rules compare it
  /// verbatim against the auth token email, lowercased).
  final String inviteeEmail;

  /// Optional human name supplied by the inviter (display only).
  final String? displayName;

  /// Non-privileged role granted on acceptance (never owner/admin).
  final UserRole role;

  final InvitationStatus status;

  /// Uid of the owner/admin who created the invitation.
  final String invitedBy;

  /// Uid that accepted, once accepted; null while pending/revoked.
  final String? acceptedByUid;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime expiresAt;

  bool get isPending => status == InvitationStatus.pending;

  /// Client-side expiry hint (rules enforce authoritatively).
  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);

  static String normalizeEmail(String raw) => raw.trim().toLowerCase();

  factory BusinessInvitation.fromMap(String id, Map<String, dynamic> map) =>
      BusinessInvitation(
        id: id,
        businessId: stringOrEmpty(map['businessId']),
        inviteeEmail: stringOrEmpty(map['inviteeEmail']),
        displayName: trimmedOrNull(map['displayName']),
        role: UserRole.parseOrLeastPrivileged(map['role'] as String?),
        status:
            InvitationStatus.tryParse(map['status'] as String?) ??
            InvitationStatus.pending,
        invitedBy: stringOrEmpty(map['invitedBy']),
        acceptedByUid: trimmedOrNull(map['acceptedByUid']),
        createdAt: dateTimeFromFirestore(map['createdAt']) ?? DateTime.now(),
        updatedAt: dateTimeFromFirestore(map['updatedAt']) ?? DateTime.now(),
        expiresAt: dateTimeFromFirestore(map['expiresAt']) ?? DateTime.now(),
      );

  factory BusinessInvitation.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) => BusinessInvitation.fromMap(
    doc.id,
    doc.data() ?? const <String, dynamic>{},
  );

  /// Payload for a new pending invitation (server timestamps stamped;
  /// expiry is a concrete future timestamp the rules compare against
  /// request.time at acceptance).
  Map<String, dynamic> toCreateMap({required FieldValue serverTimestamp}) =>
      <String, dynamic>{
        'id': id,
        'businessId': businessId,
        'inviteeEmail': inviteeEmail,
        'displayName': displayName,
        'role': role.value,
        'status': status.value,
        'invitedBy': invitedBy,
        'acceptedByUid': null,
        'createdAt': serverTimestamp,
        'updatedAt': serverTimestamp,
        'expiresAt': Timestamp.fromDate(expiresAt),
      };

  /// Full-document payload for accept/revoke transitions. Identity
  /// fields are preserved from the stored document (rules freeze them
  /// via unchanged()); createdAt round-trips as a Timestamp.
  Map<String, dynamic> toStatusMap({
    required InvitationStatus nextStatus,
    String? acceptedByUid,
    required FieldValue serverTimestamp,
  }) => <String, dynamic>{
    'id': id,
    'businessId': businessId,
    'inviteeEmail': inviteeEmail,
    'displayName': displayName,
    'role': role.value,
    'status': nextStatus.value,
    'invitedBy': invitedBy,
    'acceptedByUid': acceptedByUid,
    'createdAt': Timestamp.fromDate(createdAt),
    'updatedAt': serverTimestamp,
    'expiresAt': Timestamp.fromDate(expiresAt),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BusinessInvitation &&
          other.id == id &&
          other.businessId == businessId &&
          other.inviteeEmail == inviteeEmail &&
          other.role == role &&
          other.status == status &&
          other.invitedBy == invitedBy &&
          other.acceptedByUid == acceptedByUid &&
          other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(
    id,
    businessId,
    inviteeEmail,
    role,
    status,
    invitedBy,
    acceptedByUid,
    expiresAt,
  );

  @override
  String toString() =>
      'BusinessInvitation($id -> $inviteeEmail/${role.value}/${status.value})';
}
