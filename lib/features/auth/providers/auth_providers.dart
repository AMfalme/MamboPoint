import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository.dart';

/// Auth repository instance behind a provider.
///
/// Every layer takes the repository from here so tests can swap in a stub
/// through `ProviderScope(overrides: [...])` without touching widget code.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});
