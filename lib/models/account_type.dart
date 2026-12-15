/// The kind of account a user registers with.
///
/// An account type is a *registration-time choice*, persisted on the
/// global profile (`users/{uid}.accountType`) and never changed afterwards:
///
/// - [customer]: shops on the public storefront. Has no businesses and
///   never enters the private business area (the previous task's
///   `Customer` role).
/// - [businessOwner]: may create businesses and becomes their `owner`
///   member. A business owner can still also be a member (with any role)
///   of other businesses created by other people.
enum AccountType {
  customer('customer', 'Customer'),
  businessOwner('business_owner', 'Business Owner');

  const AccountType(this.value, this.label);

  /// Value stored in Firestore (`users/{uid}.accountType`).
  final String value;

  /// Human-readable label shown in the registration UI.
  final String label;

  /// Whether this account type may create businesses.
  bool get canCreateBusiness => this == AccountType.businessOwner;

  /// Parses a persisted account type. Returns `null` for unknown input so
  /// callers can distinguish "not recorded" (legacy profiles created
  /// before account types existed) from an explicit choice.
  static AccountType? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final AccountType type in AccountType.values) {
      if (type.value == needle) return type;
    }
    return null;
  }
}
