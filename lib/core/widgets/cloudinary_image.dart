import 'package:flutter/material.dart';

import '../../core/services/cloudinary_service.dart';

/// A neutral tile shown when there is no usable photo.
///
/// Mirrors the placeholder style used by [ProductThumbnail] so a catalogue
/// with missing photos still looks deliberate.
Widget _cloudinaryPlaceholder(BuildContext context, [double? size]) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final double extent = size ?? 40;

  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
    ),
    alignment: Alignment.center,
    child: Icon(
      Icons.image_outlined,
      size: extent * 0.48,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.9),
    ),
  );
}

/// Displays an image stored in Cloudinary.
///
/// Resolution sources:
///
/// * [url] — a pre-resolved Cloudinary secure URL (or any image URL).
/// * [publicId] + [service] — builds the delivery URL through
///   [CloudinaryService.buildUrl], so resizing, quality and format
///   transformations are applied before the image is downloaded.
///
/// Features:
///
/// * Loading indicator while the image downloads.
/// * Graceful fallback to [errorBuilder] (or a neutral placeholder) when the
///   image cannot load, so broken images never show a broken-image icon.
/// * Network image caching via Flutter's default image cache — the same URL is
///   never downloaded twice while it stays cached.
/// * Works on Flutter Web, Android and iOS.
///
/// Usage:
///
/// ```dart
/// // Transformed, optimized delivery: 400px wide, auto quality, WebP.
/// CloudinaryImage.publicId(
///   publicId: product.imagePublicId!,
///   service: ref.read(cloudinaryServiceProvider),
///   transformation: const CloudinaryTransformation(
///     width: 400,
///     quality: 85,
///     format: 'webp',
///   ),
///   width: 120,
///   height: 120,
/// )
///
/// // Raw secure URL.
/// CloudinaryImage.url(url: product.imageUrl, size: 40);
/// ```
class CloudinaryImage extends StatelessWidget {
  /// Displays an already-resolved [url] (normally a Cloudinary secure URL).
  ///
  /// A blank or null URL renders the neutral placeholder.
  CloudinaryImage.url({
    super.key,
    String? url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorBuilder,
  }) : imageUrl = (url ?? '').trim(),
        publicId = null,
        service = null,
        transformation = null;

  /// Builds the delivery URL from [publicId] using [service] and any
  /// [transformation] options forwarded to [CloudinaryService.buildUrl].
  CloudinaryImage.publicId({
    super.key,
    required this.publicId,
    required this.service,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.transformation,
    this.errorBuilder,
  }) : imageUrl = _buildImageUrl(service, publicId, transformation);

  /// Image URL to display. Empty when there is nothing to show.
  final String imageUrl;

  /// Cloudinary public id, used with [service] to build the delivery URL.
  final String? publicId;

  /// Service used to build the delivery URL from [publicId].
  final CloudinaryService? service;

  /// Optional transformation applied when building the URL from [publicId].
  final CloudinaryTransformation? transformation;

  /// Displayed width, in logical pixels.
  final double? width;

  /// Displayed height, in logical pixels.
  final double? height;

  /// How to inscribe the image into its bounds.
  final BoxFit fit;

  /// Widget shown when the image cannot load. Defaults to a neutral
  /// placeholder matching the rest of the app.
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;

  /// Computes the delivery URL from [service], [publicId] and [transformation].
  ///
  /// Extracted as a static so it can run in the initializer list.
  static String _buildImageUrl(
    CloudinaryService? service,
    String? publicId,
    CloudinaryTransformation? transformation,
  ) {
    if (service == null || publicId == null || publicId.isEmpty) return '';
    return service.buildUrl(
      publicId: publicId,
      width: transformation?.width,
      height: transformation?.height,
      quality: transformation?.quality,
      format: transformation?.format,
      crop: transformation?.crop ?? 'fill',
    );
  }

  @override
  Widget build(BuildContext context) {
    final String url = imageUrl.trim();

    if (url.isEmpty) {
      final double? extent = width ?? height;
      return _cloudinaryPlaceholder(context, extent);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (BuildContext context, Object error,
                StackTrace? stackTrace) =>
            errorBuilder != null
                ? errorBuilder!(context, error, stackTrace)
                : _cloudinaryPlaceholder(context, width ?? height),
        loadingBuilder: (
          BuildContext context,
          Widget child,
          ImageChunkEvent? progress,
        ) {
          if (progress == null) return child;
          return _cloudinaryPlaceholder(context, width ?? height);
        },
      ),
    );
  }
}

/// Transformation options for [CloudinaryImage.publicId].
@immutable
class CloudinaryTransformation {
  const CloudinaryTransformation({
    this.width,
    this.height,
    this.quality,
    this.format,
    this.crop = 'fill',
  });

  /// Displayed width in pixels; Cloudinary scales the asset down to this.
  final int? width;

  /// Displayed height in pixels.
  final int? height;

  /// Output quality, e.g. `85` or `100`. Use `null` for `q_auto`.
  final int? quality;

  /// Forced output format, e.g. `webp`, `jpg`, `png`.
  final String? format;

  /// Resize crop mode, e.g. `fill`, `limit`, `fit`. Defaults to `fill`.
  final String crop;
}
