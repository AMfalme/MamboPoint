import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../data/business_repository.dart';

/// Business-creation repository behind a provider, mirroring how the
/// auth and product repositories are exposed so tests can swap it.
final Provider<BusinessCreationRepository> businessRepositoryProvider =
    Provider<BusinessCreationRepository>(
      (ref) => BusinessCreationRepository(ref.watch(firestoreProvider)),
    );
