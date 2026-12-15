import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/utils/firestore_converters.dart';

/// A tenant (shop) inside MamboPoint.
///
/// Document: `businesses/{businessId}`
///
/// The `id` field must always equal the document id; `firestore.rules`
/// enforces this so a document can never be moved between tenants.
class Business {
  const Business({
    required this.id,
    required this.name,
    required this.ownerId,
    this.businessType = '',
    this.contactEmail = '',
    this.contactPhone = '',
    this.address = '',
    this.currency = defaultCurrency,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
  });

  /// MamboPoint launches with Kenyan Shilling only (spec section 36).
  static const String defaultCurrency = 'KES';

  final String id;
  final String name;

  /// What kind of business this is (e.g. `Grocery`, `Pharmacy`).
  ///
  /// Empty on legacy businesses created before this field existed.
  final String businessType;

  /// Public contact details collected at business creation. Empty on
  /// legacy businesses.
  final String contactEmail;
  final String contactPhone;

  /// Optional trading address. Empty when not provided (or legacy).
  final String address;

  /// uid of the user who registered the business.
  final String ownerId;

  /// Uppercase ISO-4217 code, validated by `firestore.rules`.
  final String currency;

  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;

  factory Business.fromMap(String id, Map<String, dynamic> map) {
    final String currency = stringOrEmpty(map['currency']).toUpperCase();
    return Business(
      id: id,
      name: stringOrEmpty(map['name']),
      // Legacy businesses have no type/contact fields: default to empty
      // rather than failing, and never invent values for them.
      businessType: stringOrEmpty(map['businessType']),
      contactEmail: stringOrEmpty(map['contactEmail']),
      contactPhone: stringOrEmpty(map['contactPhone']),
      address: stringOrEmpty(map['address']),
      ownerId: stringOrEmpty(map['ownerId']),
      currency: currency.length == 3 ? currency : defaultCurrency,
      isActive: boolFrom(map['isActive'], fallback: true),
      createdAt: dateTimeFromFirestore(map['createdAt']),
      updatedAt: dateTimeFromFirestore(map['updatedAt']),
      createdBy: trimmedOrNull(map['createdBy']),
    );
  }

  factory Business.fromDocument(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Business.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'name': name,
    'businessType': businessType,
    'contactEmail': contactEmail,
    'contactPhone': contactPhone,
    'address': address,
    'ownerId': ownerId,
    'currency': currency,
    'isActive': isActive,
    'createdAt': timestampFromFirestore(createdAt),
    'updatedAt': timestampFromFirestore(updatedAt),
    'createdBy': createdBy,
  };

  Business copyWith({
    String? name,
    String? businessType,
    String? contactEmail,
    String? contactPhone,
    String? address,
    String? ownerId,
    String? currency,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? createdBy,
  }) => Business(
    id: id,
    name: name ?? this.name,
    businessType: businessType ?? this.businessType,
    contactEmail: contactEmail ?? this.contactEmail,
    contactPhone: contactPhone ?? this.contactPhone,
    address: address ?? this.address,
    ownerId: ownerId ?? this.ownerId,
    currency: currency ?? this.currency,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    createdBy: createdBy ?? this.createdBy,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Business &&
          other.id == id &&
          other.name == name &&
          other.businessType == businessType &&
          other.contactEmail == contactEmail &&
          other.contactPhone == contactPhone &&
          other.address == address &&
          other.ownerId == ownerId &&
          other.currency == currency &&
          other.isActive == isActive &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.createdBy == createdBy;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    businessType,
    contactEmail,
    contactPhone,
    address,
    ownerId,
    currency,
    isActive,
    createdAt,
    updatedAt,
    createdBy,
  );

  @override
  String toString() => 'Business(id: $id, name: $name, currency: $currency)';
}
