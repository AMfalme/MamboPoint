import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/firestore_converters.dart';
import '../core/utils/search_tokens.dart';

/// A supplier of products for a business.
///
/// Document: `businesses/{businessId}/suppliers/{supplierId}`
///
/// Suppliers are never hard-deleted; they are deactivated so historical
/// purchases keep a valid reference.
class Supplier {
  Supplier({
    required this.id,
    required String name,
    String? contactPerson,
    String? phone,
    String? email,
    String? address,
    String? notes,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.updatedBy,
  })  : name = name.trim(),
        contactPerson = trimmedOrNull(contactPerson),
        phone = trimmedOrNull(phone),
        email = trimmedOrNull(email),
        address = trimmedOrNull(address),
        notes = trimmedOrNull(notes);

  final String id;
  final String name;
  final String? contactPerson;
  final String? phone;
  final String? email;
  final String? address;
  final String? notes;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;
  final String? updatedBy;

  /// Lowercase name, persisted for case-insensitive sorting and matching.
  String get nameLower => normalizeName(name);

  factory Supplier.fromMap(String id, Map<String, dynamic> map) => Supplier(
        id: id,
        name: stringOrEmpty(map['name']),
        contactPerson: trimmedOrNull(map['contactPerson']),
        phone: trimmedOrNull(map['phone']),
        email: trimmedOrNull(map['email']),
        address: trimmedOrNull(map['address']),
        notes: trimmedOrNull(map['notes']),
        isActive: boolFrom(map['isActive'], fallback: true),
        createdAt: dateTimeFromFirestore(map['createdAt']),
        updatedAt: dateTimeFromFirestore(map['updatedAt']),
        createdBy: trimmedOrNull(map['createdBy']),
        updatedBy: trimmedOrNull(map['updatedBy']),
      );

  factory Supplier.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Supplier.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'name': name,
    'nameLower': nameLower,
    'contactPerson': contactPerson,
    'phone': phone,
    'email': email,
    'address': address,
    'notes': notes,
    'isActive': isActive,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(updatedAt),
    'createdBy': createdBy ?? '',
    'updatedBy': updatedBy ?? '',
  };

  /// Payload for `set()` on a new document.
  Map<String, dynamic> toCreateMap({
    required String uid,
    required String documentId,
    required FieldValue serverTimestamp,
  }) => <String, dynamic>{
    ...toMap(),
    'id': documentId,
    'createdAt': serverTimestamp,
    'updatedAt': serverTimestamp,
    'createdBy': uid,
    'updatedBy': uid,
  };

  /// Payload for `update()`/`set()` on an existing document.
  Map<String, dynamic> toUpdateMap({
    required String uid,
    required FieldValue serverTimestamp,
  }) => <String, dynamic>{
    ...toMap(),
    'updatedAt': serverTimestamp,
    'updatedBy': uid,
  };

  Supplier copyWith({
    String? name,
    String? contactPerson,
    String? phone,
    String? email,
    String? address,
    String? notes,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? createdBy,
    String? updatedBy,
  }) => Supplier(
        id: id,
        name: name ?? this.name,
        contactPerson: contactPerson ?? this.contactPerson,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        address: address ?? this.address,
        notes: notes ?? this.notes,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        createdBy: createdBy ?? this.createdBy,
        updatedBy: updatedBy ?? this.updatedBy,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Supplier &&
          other.id == id &&
          other.name == name &&
          other.contactPerson == contactPerson &&
          other.phone == phone &&
          other.email == email &&
          other.isActive == isActive &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        contactPerson,
        phone,
        email,
        isActive,
        createdAt,
        updatedAt,
      );

  @override
  String toString() => 'Supplier(id: $id, name: $name, isActive: $isActive)';
}
