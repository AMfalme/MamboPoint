/// Roles supported by MamboPoint (spec section 23).
/// These values are persisted in Firestore and validated by firestore.rules.
/// Extend as needed for your business structure.
enum UserRole {
  /// The user who created (and owns) a business. This is the value
  /// `firestore.rules` validates in `users.role` and `members.role`, and
  /// the role granted by the membership bootstrap.
  owner('owner'),
  super_admin('super_admin'),
  admin('admin'),
  manager('manager'),
  cashier('cashier'),
  inventory_manager('inventory_manager'),
  customer('customer'),
  staff('staff');

  const UserRole(this.value);

  /// Value stored in Firestore (`users/{uid}.role`).
  final String value;

  /// Parses a persisted role value. Returns `null` for unknown input so
  /// callers can distinguish "missing role" from "staff".
  static UserRole? tryParse(String? raw) {
    if (raw == null) return null;
    final String needle = raw.trim().toLowerCase();
    for (final UserRole role in UserRole.values) {
      if (role.value == needle) return role;
    }
    return null;
  }

  /// Parses a persisted role value, falling back to the least privileged
  /// role when the value is missing or unrecognised.
  static UserRole parseOrLeastPrivileged(String? raw) => tryParse(raw) ?? UserRole.staff;

  /// Role hierarchy: owner and super_admin have all permissions, admin and
  /// manager share product-management rights, cashier and staff are
  /// read-only/limited.
  ///
  /// Order matters: owner/super_admin > admin > manager > cashier > staff.
  bool get isSuperAdmin => this == UserRole.super_admin;

  /// Whether this role owns its business (the creator of the tenant).
  bool get isOwner => this == UserRole.owner;

  /// Owner, Admin and Manager additionally manage business settings and team members.
  bool get isAdministrative => switch (this) {
    UserRole.owner || UserRole.super_admin || UserRole.admin => true,
    UserRole.manager || UserRole.inventory_manager || UserRole.cashier || UserRole.staff => false,
    UserRole.customer => false,
  };

  /// Whether this role may create/edit/deactivate products.
  ///
  /// Mirrors `canManageProducts` in `firestore.rules` **exactly**
  /// (`owner`, `admin`, `manager`). Cashiers may sell (see
  /// `sellerRoles`) and inventory managers/staff are read-only for
  /// products — the UI must not offer product writes the server will
  /// always deny.
  bool get isManagerial => switch (this) {
    UserRole.owner || UserRole.admin || UserRole.manager => true,
    UserRole.super_admin ||
    UserRole.cashier ||
    UserRole.inventory_manager ||
    UserRole.staff ||
    UserRole.customer => false,
  };

  /// Mirrors `canViewProducts` in firestore.rules: every role may view.
  bool get canViewProducts => true;

  /// Mirrors `canManageProducts` in firestore.rules.
  bool get canManageProducts => isManagerial;

  /// Mirrors `canDeactivateProducts` in firestore.rules.
  bool get canDeactivateProducts => isManagerial;

  /// Mirrors `canManageCategories` in firestore.rules.
  bool get canManageCategories => isManagerial;

  /// Mirrors `canManageBusiness` in firestore.rules.
  bool get canManageBusiness => isAdministrative;

  /// Human readable label for the UI.
  String get label => switch (this) {
    UserRole.owner => 'Owner',
    UserRole.super_admin => 'Super Admin',
    UserRole.admin => 'Admin',
    UserRole.manager => 'Manager',
    UserRole.cashier => 'Cashier',
    UserRole.inventory_manager => 'Inventory Manager',
    UserRole.customer => 'Customer',
    UserRole.staff => 'Staff',
  };
}
