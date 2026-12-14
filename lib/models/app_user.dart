import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/firestore_converters.dart';
import 'business.dart';
import 'user_role.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.businessId,
    required this.role,
    this.email = '',
    this.displayName = '',
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
    this.lastLoginAt,
    this.permissions = const [],
  });

  final String uid;
  final String businessId;
  final UserRole role;
  final String email;
  final String displayName;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastLoginAt;
  final List<String> permissions;

  String get friendlyName {
    if (displayName.trim().isNotEmpty) return displayName.trim();
    if (email.contains('@')) return email.split('@').first;
    return email;
  }

  bool hasPermission(String permission) => permissions.contains(permission);

  bool get canManageProducts => role.canManageProducts;
  bool get canDeactivateProducts => role.canDeactivateProducts;
  bool get canManageCategories => role.canManageCategories;
  bool get canManageBusiness => role.canManageBusiness;

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) => AppUser(
    uid: trimmedOrNull(map['uid']) ?? uid,
    businessId: stringOrEmpty(map['businessId']),
    role: UserRole.parseOrLeastPrivileged(map['role'] as String?),
    email: stringOrEmpty(map['email']),
    displayName: stringOrEmpty(map['displayName']),
    isActive: boolFrom(map['isActive'], fallback: true),
    createdAt: dateTimeFromFirestore(map['createdAt']),
    updatedAt: dateTimeFromFirestore(map['updatedAt']),
    lastLoginAt: dateTimeFromFirestore(map['lastLoginAt']),
    permissions: List<String>.from(map['permissions'] ?? []),
  );

  factory AppUser.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      AppUser.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  Map<String, dynamic> toMap() => <String, dynamic>{
    'uid': uid,
    'businessId': businessId,
    'role': role.value,
    'email': email,
    'displayName': displayName,
    'isActive': isActive,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(updatedAt),
    'lastLoginAt': timestampFromFirestore(lastLoginAt),
    'permissions': permissions,
  };

  static Map<String, dynamic> newOwnerMap({
    required String uid,
    required String businessId,
    required String email,
    required String displayName,
    required FieldValue serverTimestamp,
  }) => <String, dynamic>{
    'uid': uid,
    'businessId': businessId,
    'role': UserRole.super_admin.value,
    'email': email.trim(),
    'displayName': displayName.trim(),
    'isActive': true,
    'createdAt': serverTimestamp,
    'updatedAt': serverTimestamp,
  };

  static Map<String, dynamic> newBusinessMap({
    required String businessId,
    required String name,
    required String uid,
    String currency = Business.defaultCurrency,
    required FieldValue serverTimestamp,
  }) => <String, dynamic>{
    'id': businessId,
    'name': name.trim(),
    'ownerId': uid,
    'currency': currency.toUpperCase(),
    'isActive': true,
    'createdAt': serverTimestamp,
    'updatedAt': serverTimestamp,
    'createdBy': uid,
  };

  AppUser copyWith({
    String? businessId,
    UserRole? role,
    String? email,
    String? displayName,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastLoginAt,
    List<String>? permissions,
  }) => AppUser(
    uid: uid,
    businessId: businessId ?? this.businessId,
    role: role ?? this.role,
    email: email ?? this.email,
    displayName: displayName ?? this.displayName,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastLoginAt: lastLoginAt ?? this.lastLoginAt,
    permissions: permissions ?? this.permissions,
  );

  @override
  bool operator ==(Object other) => identical(this, other) ||
      other is AppUser &&
          other.uid == uid &&
          other.businessId == businessId &&
          other.role == role &&
          other.email == email &&
          other.displayName == displayName &&
          other.isActive == isActive &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.lastLoginAt == lastLoginAt &&
          ListEquality().equals(other.permissions, permissions);

  @override
  int get hashCode => Object.hash(
    uid,
    businessId,
    role,
    email,
    displayName,
    isActive,
    createdAt,
    updatedAt,
    lastLoginAt,
    permissions,
  );

  @override
  String toString() => 'AppUser(uid: $uid, businessId: $businessId, role: ${role.value})';
}
