import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_destination.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../../models/user_role.dart';
import '../providers/session_providers.dart';
import 'login_page.dart';

/// Gates the private business area behind authentication.
///
/// The public Shop is the landing page and is *not* gated: anyone,
/// signed in or not, can browse it. [child] is the private business area
/// (dashboard, inventory, sales, reports, ...) and is only shown to a
/// signed-in user whose role belongs to a business — see
/// [isBusinessUserRole]. Use [requiresAuthentication] to switch widgets.
class AuthGate extends ConsumerWidget {
  const AuthGate({
    super.key,
    required this.child,
    this.publicChild,
    this.destination = AppDestination.shop,
  });

  /// Private business area, shown only to authorised business users.
  final Widget child;

  /// Public page shown when [destination] does not require authentication
  /// (the Shop). Falls back to [child] when omitted.
  final Widget? publicChild;

  /// Destination being gated. Defaults to the public Shop.
  final AppDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Public destinations are never gated, whatever the auth state — this
    // is what keeps a refresh on `/` on the Shop instead of bouncing to
    // the login page while Firebase restores the session.
    if (!destination.requiresAuthentication) {
      return publicChild ?? child;
    }

    final user = ref.watch(authStateChangesProvider);

    return user.when(
      data: (User? user) {
        if (user == null) {
          return const LoginPage();
        }
        final UserRole? role = ref.watch(currentUserRoleProvider);
        // Invitation acceptance: a signed-in user with no business
        // role yet must still reach User Management to accept an
        // invitation. The page itself is read-safe without a business,
        // and all writes remain rules-governed.
        final bool isInviteeLanding =
            destination == AppDestination.userManagement;
        return isBusinessUserRole(role) || isInviteeLanding
            ? child
            : const LoginPage();
      },
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, __) => const LoginPage(),
    );
  }
}
