import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../models/business_membership.dart';
import '../../auth/providers/session_providers.dart';
import '../data/business_repository.dart';
import '../data/member_repository.dart';

/// Business-creation repository behind a provider, mirroring how the
/// auth and product repositories are exposed so tests can swap it.
final Provider<BusinessCreationRepository> businessRepositoryProvider =
    Provider<BusinessCreationRepository>(
      (ref) => BusinessCreationRepository(ref.watch(firestoreProvider)),
    );

/// Member management repository behind a provider.
final Provider<MemberRepository> memberRepositoryProvider =
    Provider<MemberRepository>(
      (ref) => MemberRepository(
        ref.watch(firestoreProvider),
        ref.watch(firebaseAuthProvider),
      ),
    );

/// Live member list for the active business (User Management page).
/// Family-scoped by businessId via requireBusinessIdProvider, so
/// switching tenants re-subscribes automatically.
final StreamProvider<List<BusinessMembership>> businessMembersProvider =
    StreamProvider<List<BusinessMembership>>((ref) {
      final String businessId = ref.watch(requireBusinessIdProvider);
      return ref.watch(memberRepositoryProvider).watchMembers(businessId);
    });
