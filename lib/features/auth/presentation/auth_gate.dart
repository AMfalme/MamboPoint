import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import 'login_page.dart';

/// Gates the application behind authentication.
///
/// Listens to Firebase auth state changes. When no user is signed in, the
/// [LoginPage] is shown. When a user is signed in, [child] (the main app)
/// is shown.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateChangesProvider);

    return user.when(
      data: (User? user) {
        if (user == null) {
          return const LoginPage();
        }
        return child;
      },
      loading: () => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      ),
      error: (_, __) => const LoginPage(),
    );
  }
}
