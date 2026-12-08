/// Centralized Cloudinary configuration for MamboPoint.
///
/// Every Cloudinary setting lives here so credentials and endpoint strings are
/// never scattered through the application.
///
/// Values can be overridden at build time with `--dart-define`, e.g.:
///
///   flutter run --dart-define=CLOUDINARY_CLOUD_NAME=mycloud \
///               --dart-define=CLOUDINARY_UPLOAD_PRESET=mypreset
///
/// Only values safe to ship in the client are configured here: the cloud
/// name and the unsigned upload preset. The Cloudinary API secret and every
/// privileged operation (deletion, signed uploads) live exclusively on a
/// trusted backend.
class CloudinaryConfig {
  const CloudinaryConfig._();

  /// Cloudinary cloud name.
  static const String cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'sauzitravels',
  );

  /// Unsigned upload preset. Unsigned uploads are restricted to this preset.
  static const String uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'mambopoint',
  );

  /// Endpoint of the trusted backend that deletes Cloudinary assets, if any.
  ///
  /// Empty when no deletion backend is configured. [CloudinaryService.deleteImage]
  /// throws before any network call in that case.
  static const String deletionEndpoint = String.fromEnvironment(
    'CLOUDINARY_DELETE_ENDPOINT',
    defaultValue: '',
  );

  /// Base URL of the Cloudinary REST Upload API (unsigned mode).
  static String get uploadUrl =>
      'https://api.cloudinary.com/v1_1/$cloudName/upload';

  /// Base URL for secure image delivery (without /upload segment,
  /// [buildUrl] adds it as needed).
  static String get secureDeliveryUrl =>
      'https://res.cloudinary.com/$cloudName';

  /// Root folder for every MamboPoint asset. No asset is uploaded outside it.
  static const String rootFolder = 'mambopoint';

  /// Sub-folders under [rootFolder]. Public ids are namespaced by these
  /// folders so public ids and delivery URLs stay collision-free.
  static String productFolder({String? businessId}) => businessId == null
      ? '$rootFolder/products'
      : '$rootFolder/products/$businessId';

  static const String categoryFolder = '$rootFolder/categories';
  static const String userProfileFolder = '$rootFolder/users/profiles';
  static String businessLogoFolder(String businessId) =>
      '$rootFolder/businesses/$businessId/logos';
  static const String receiptFolder = '$rootFolder/receipts';
  static const String bannerFolder = '$rootFolder/banners';
  static const String marketingFolder = '$rootFolder/marketing';

  /// Image formats accepted for upload. Cloudinary supports all of these as
  /// image uploads, including SVG (delivered as image/svg+xml).
  static const Set<String> allowedFormats = <String>{
    'svg',
    'jpg',
    'jpeg',
    'png',
    'webp',
  };

  /// Whether [extension] (a file extension without a leading dot) may be
  /// uploaded.
  static bool isAllowedFormat(String extension) =>
      allowedFormats.contains(extension.toLowerCase());

  /// MIME type for [fileName], derived from its extension. Defaults to
  /// `application/octet-stream` when the extension is unknown.
  static String mimeType(String fileName) {
    final String extension = fileName.contains('.')
        ? fileName.substring(fileName.lastIndexOf('.') + 1)
        : '';
    return switch (extension.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'svg' => 'image/svg+xml',
      _ => 'application/octet-stream',
    };
  }

  /// Maximum upload size in bytes. Kept in sync with `ProductLimits.maxImageBytes`
  /// (5 MB); both client validation and `storage.rules` use the same bound.
  static const int maxFileSize = 5 * 1024 * 1024;

  /// Whether a deletion backend endpoint is configured.
  static bool get deletionConfigured => deletionEndpoint.isNotEmpty;
}
