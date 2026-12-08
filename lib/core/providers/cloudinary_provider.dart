import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_providers.dart';
import '../services/cloudinary_service.dart';

/// Cloudinary service instance behind a provider.
///
/// Like the Firebase providers in `firebase_providers.dart`, every layer takes
/// the service from here so tests can swap in a stub through
/// `ProviderScope(overrides: [...])` without touching widget or notifier code.
final cloudinaryServiceProvider = Provider<CloudinaryService>((ref) {
  return CloudinaryService();
});

/// Deletes the Cloudinary asset [publicId] through the app's trusted backend,
/// passing the current user's Firebase ID token so the backend can authorize
/// the request.
///
/// Requires `CLOUDINARY_DELETE_ENDPOINT` to be configured and a deletion
/// callback wired into `CloudinaryService`; otherwise throws a
/// `CloudinaryException` before any network call is made.
///
/// The client never deletes assets directly or unauthenticated.
Future<void> deleteCloudinaryImage({
  required WidgetRef ref,
  required String publicId,
}) async {
  final FirebaseAuth auth = ref.read(firebaseAuthProvider);
  final CloudinaryService service = ref.read(cloudinaryServiceProvider);

  final User? user = auth.currentUser;
  if (user == null) {
    throw const CloudinaryException(
      userMessage: 'Please sign in to manage images.',
      technicalMessage: 'No signed-in user for image deletion',
      code: 'no-session',
    );
  }

  final String? idToken = await user.getIdToken();
  if (idToken == null) {
    throw const CloudinaryException(
      userMessage: 'We couldn\'t authenticate this request.',
      technicalMessage: 'Unable to obtain Firebase ID token',
      code: 'no-id-token',
    );
  }

  return service.deleteImage(publicId: publicId, idToken: idToken);
}