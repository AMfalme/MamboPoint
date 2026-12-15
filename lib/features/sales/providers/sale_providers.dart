import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../models/user_role.dart';
import '../../auth/providers/session_providers.dart';
import '../data/sale_repository.dart';

/// Sale repository behind a provider, mirroring the product providers.
final Provider<SaleRepository> saleRepositoryProvider =
    Provider<SaleRepository>(
      (ref) => SaleRepository(ref.watch(firestoreProvider)),
    );

/// Roles that may complete a POS sale in the active business.
///
/// Sellers are deliberately wider than product managers: cashiers ring
/// up sales without being able to edit the catalogue. Inventory
/// managers and staff are read-only for this phase, matching the
/// staff read-only stance in `firestore.rules`.
const Set<UserRole> sellerRoles = <UserRole>{
  UserRole.owner,
  UserRole.super_admin,
  UserRole.admin,
  UserRole.manager,
  UserRole.cashier,
};

/// Whether [role] may complete a sale (see [sellerRoles]).
bool isSellerRole(UserRole? role) =>
    role != null && sellerRoles.contains(role);

/// Whether the signed-in user may complete a sale in the active
/// business. The rules enforce the same set server-side.
final Provider<bool> canSellProductsProvider = Provider<bool>((ref) {
  return isSellerRole(ref.watch(currentUserRoleProvider));
});
