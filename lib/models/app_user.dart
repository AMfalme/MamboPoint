import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/firestore_converters.dart';
import 'account_type.dart';
import 'business.dart';
import 'user_role.dart';

/// The global user profile: `users/{uid}`.
///
/// One document per Firebase Auth account, shared across every business
/// the user belongs to. Per-business roles live on membership documents
/// (`businesses/{businessId}/members/{uid}`); [businessId] and [role]
/// here are the *primary* business mirror kept for backwards
/// compatibility with existing queries and rules.
class AppUser {
  const AppUser({
    required this.uid,
    required this.businessId,
    required this.role,
    required this.accountType,
    this.email = '',
    this.displayName = '',
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
    this.lastLoginAt,
    this.permissions = const [],
  });

  final String uid;

  /// Primary business id. Empty for customers and for business owners who
  /// have not created a business yet.
  final String businessId;
  final UserRole role;

  /// Registration-time account choice. Immutable once created.
  final AccountType accountType;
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

  bool get isCustomer => accountType == AccountType.customer;
  bool get isBusinessOwner => accountType == AccountType.businessOwner;

  /// Infers the account type for profiles written before account types
  /// existed: any profile with a business role was a business user,
  /// customers are the rest.
  static AccountType inferAccountType(UserRole role) =>
      role == UserRole.customer
          ? AccountType.customer
          : AccountType.businessOwner;

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    final UserRole role = UserRole.parseOrLeastPrivileged(
      map['role'] as String?,
    );
    return AppUser(
      uid: trimmedOrNull(map['uid']) ?? uid,
      businessId: stringOrEmpty(map['businessId']),
      role: role,
      accountType:
          AccountType.tryParse(map['accountType'] as String?) ??
          inferAccountType(role),
      email: stringOrEmpty(map['email']),
      displayName: stringOrEmpty(map['displayName']),
      isActive: boolFrom(map['isActive'], fallback: true),
      createdAt: dateTimeFromFirestore(map['createdAt']),
      updatedAt: dateTimeFromFirestore(map['updatedAt']),
      lastLoginAt: dateTimeFromFirestore(map['lastLoginAt']),
      permissions: List<String>.from(map['permissions'] ?? []),
    );
  }

  factory AppUser.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      AppUser.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  Map<String, dynamic> toMap() => <String, dynamic>{
    'uid': uid,
    'businessId': businessId,
    'accountType': accountType.value,
    'role': role.value,
    'email': email,
    'displayName': displayName,
    'isActive': isActive,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(updatedAt),
    'lastLoginAt': timestampFromFirestore(lastLoginAt),
    'permissions': permissions,
  };

  /// Profile payload for a customer registration.
  ///
  /// Customers have no business: `businessId` is empty and `role` is
  /// `customer`, which the security rules accept only for a self-created
  /// document with matching `accountType`.
  static Map<String, dynamic> newCustomerMap({
    required String uid,
    required String email,
    required String displayName,
    required FieldValue serverTimestamp,
  }) =>
      <String, dynamic>{
        'uid': uid,
        'accountType': AccountType.customer.value,
        'businessId': '',
        'role': UserRole.customer.value,
        'email': email.trim(),
        'displayName': displayName.trim(),
        'isActive': true,
        'createdAt': serverTimestamp,
        'updatedAt': serverTimestamp,
        'lastLoginAt': serverTimestamp,
        'permissions': <String>[],
      };

  /// Profile payload for a business-owner registration, before any
  /// business exists.
  ///
  /// `role` is the least-privileged `staff` placeholder: the real
  /// `owner` role is only granted on the membership document (and the
  /// primary mirror) *after* a business whose `ownerId` is this user has
  /// been created and verified by the rules. This prevents a brand-new
  /// account from claiming an owner role with no business behind it.
  static Map<String, dynamic> newBusinessOwnerMap({
    required String uid,
    required String email,
    required String displayName,
    required FieldValue serverTimestamp,
  }) =>
      <String, dynamic>{
        'uid': uid,
        'accountType': AccountType.businessOwner.value,
        'businessId': '',
        'role': UserRole.staff.value,
        'email': email.trim(),
        'displayName': displayName.trim(),
        'isActive': true,
        'createdAt': serverTimestamp,
        'updatedAt': serverTimestamp,
        'lastLoginAt': serverTimestamp,
        'permissions': <String>[],
      };

  static Map<String, dynamic> newBusinessMap({
    required String businessId,
    required String name,
    required String uid,
    required String businessType,
    required String contactEmail,
    required String contactPhone,
    String? address,
    String currency = Business.defaultCurrency,
    required FieldValue serverTimestamp,
  }) => <String, dynamic>{
    'id': businessId,
    'name': name.trim(),
    'businessType': businessType.trim(),
    'contactEmail': contactEmail.trim(),
    'contactPhone': contactPhone.trim(),
    'address': (address ?? '').trim(),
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
    AccountType? accountType,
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
    accountType: accountType ?? this.accountType,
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
          other.accountType == accountType &&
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
    accountType,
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
