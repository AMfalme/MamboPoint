// Cloudinary image management for MamboPoint.
//
// Talks to Cloudinary's REST Upload API in unsigned mode, so no API secret
// is required in the client. Uploads are restricted to the configured upload
// preset and to the image formats the app supports.
//
// Privileged operations (deletion) are not performed by the client: they go
// through a configurable backend callback. When no backend is wired up,
// deletion fails before any network call rather than attempting an
// unauthenticated operation.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/config/cloudinary_config.dart';
import '../../core/utils/error_mapper.dart';
import '../../core/utils/firestore_converters.dart';

/// One uploaded image and the metadata MamboPoint retains in Firestore:
/// `secure_url`, `public_id`, `format`, `width`, `height`, `resource_type`.
@immutable
class CloudinaryUploadResult {
  const CloudinaryUploadResult({
    required this.publicId,
    required this.secureUrl,
    required this.format,
    required this.width,
    required this.height,
    required this.resourceType,
    required this.bytes,
    this.url,
  });

  /// Cloudinary public id, e.g. `mambopoint/products/biz-1/abcd1234`.
  ///
  /// Used to build transformed delivery URLs and to delete the asset.
  final String publicId;

  /// HTTPS delivery URL of the uploaded asset.
  final String secureUrl;

  /// Image format returned by Cloudinary (e.g. `jpg`, `png`, `webp`, `svg`).
  final String format;

  /// Image width in pixels.
  final int width;

  /// Image height in pixels.
  final int height;

  /// Resource type returned by Cloudinary (`image`).
  final String resourceType;

  /// Uploaded file size in bytes.
  final int bytes;

  /// Non-secure HTTP delivery URL; prefer [secureUrl].
  final String? url;

  /// Whether this result carries a usable public id and URL.
  bool get isValid =>
      publicId.isNotEmpty && secureUrl.isNotEmpty;

  @override
  String toString() =>
      'CloudinaryUploadResult(publicId: $publicId, format: $format, '
      '${width}x$height, $bytes bytes)';
}

/// One image selected for upload.
@immutable
class CloudinaryImageFile {
  const CloudinaryImageFile({
    required this.bytes,
    required this.fileName,
  });

  /// Raw image bytes. Kept platform-agnostic so the service works on
  /// Flutter Web, Android and iOS alike; callers read bytes however their
  /// file picker provides them.
  final List<int> bytes;

  /// Original file name, used for the upload and for format detection.
  final String fileName;
}

/// Failure raised by [CloudinaryService]. Safe to surface to users and
/// compatible with the app's existing error handling ([mapError]).
@immutable
class CloudinaryException extends AppException {
  const CloudinaryException({
    required super.userMessage,
    super.technicalMessage,
    super.code,
  });
}

/// Client for Cloudinary's REST Upload API (unsigned mode).
class CloudinaryService {
  CloudinaryService({
    http.Client? client,
    Future<void> Function(String publicId, String idToken)? deleteImage,
  }) : _client = client ?? http.Client(),
       _deleteImage = deleteImage;

  final http.Client _client;

  /// Backend deletion callback: `(publicId, idToken) -> void`. The ID token
  /// is the caller's Firebase Authentication ID token, for the backend to
  /// authorize the deletion. `null` until a trusted backend endpoint is wired.
  final Future<void> Function(String publicId, String idToken)?
      _deleteImage;

  static const Duration _timeout = Duration(seconds: 60);
  static const int _chunkSize = 16 * 1024;

  // -----------------------------------------------------------------------
  // Upload
  // -----------------------------------------------------------------------

  /// Uploads a single image to Cloudinary under [folder].
  ///
  /// [folder] should be one of the `CloudinaryConfig.*Folder` values so all
  /// MamboPoint assets stay under the `mambopoint` root folder. An optional
  /// [publicId] pins the asset id; otherwise Cloudinary generates one.
  ///
  /// [onProgress] reports bytes sent vs total while the request body streams.
  ///
  /// Throws [CloudinaryException] for invalid input, HTTP failures and
  /// malformed responses. Validation happens before any network call.
  Future<CloudinaryUploadResult> uploadImage({
    required List<int> bytes,
    required String fileName,
    required String folder,
    String? publicId,
    void Function(int sent, int total)? onProgress,
  }) async {
    _validateFile(fileName, bytes.length);

    final Map<String, String> fields = <String, String>{
      'upload_preset': CloudinaryConfig.uploadPreset,
      'folder': folder,
      'resource_type': 'image',
      if (publicId != null && publicId.isNotEmpty) 'public_id': publicId,
    };

    http.MultipartFile file;
    try {
      file = http.MultipartFile(
        'file',
        _chunkedStream(bytes, onProgress),
        bytes.length,
        filename: fileName,
        contentType: http.MediaType.parse(CloudinaryConfig.mimeType(fileName)),
      );
    } on Exception catch (error) {
      throw CloudinaryException(
        userMessage: ErrorMessages.uploadImage,
        technicalMessage: 'Unable to prepare $fileName for upload: $error',
        code: 'invalid-file',
      );
    }

    final request =
        http.MultipartRequest('POST', Uri.parse(CloudinaryConfig.uploadUrl))
      ..fields.addAll(fields)
      ..files.add(file);

    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(_timeout);
    } on http.ClientException catch (error) {
      throw CloudinaryException(
        userMessage: ErrorMessages.unreachable,
        technicalMessage: 'Cloudinary upload request failed: $error',
        code: 'network-error',
      );
    } on TimeoutException {
      throw CloudinaryException(
        userMessage: 'The upload timed out. Please try again.',
        technicalMessage: 'Cloudinary upload exceeded $_timeout',
        code: 'timeout',
      );
    }

    late final String body;
    try {
      body = await response.stream.bytesToString();
    } catch (error) {
      throw CloudinaryException(
        userMessage: ErrorMessages.uploadImage,
        technicalMessage: 'Unable to read upload response: $error',
        code: 'unreadable-response',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _parseUploadResponse(body);
    }

    final dynamic decoded = _tryJsonDecode(body);
    final String serverMessage = decoded is Map<String, dynamic>
        ? (decoded['error'] is Map<String, dynamic>
            ? decoded['error']['message']?.toString() ?? ''
            : decoded['message']?.toString() ?? '')
        : '';
    throw CloudinaryException(
      userMessage: ErrorMessages.uploadImage,
      technicalMessage:
          'Cloudinary upload failed (HTTP ${response.statusCode})'
          '${serverMessage.isNotEmpty ? ': $serverMessage' : ''}',
      code: 'upload-failed',
    );
  }

  /// Uploads [files] one after another under [folder].
  ///
  /// Sequential uploads keep the client and the unsigned endpoint from being
  /// overwhelmed and make failures easy to attribute to a single file.
  ///
  /// [onProgress] reports completed files vs total files. Returns results in
  /// the same order as [files]; throws on the first failure.
  Future<List<CloudinaryUploadResult>> uploadImages({
    required List<CloudinaryImageFile> files,
    required String folder,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (files.isEmpty) return <CloudinaryUploadResult>[];

    final List<CloudinaryUploadResult> results = <CloudinaryUploadResult>[];
    for (int index = 0; index < files.length; index++) {
      final CloudinaryImageFile file = files[index];
      _validateFile(file.fileName, file.bytes.length);

      final CloudinaryUploadResult result = await uploadImage(
        bytes: file.bytes,
        fileName: file.fileName,
        folder: folder,
      );
      results.add(result);
      onProgress?.call(index + 1, files.length);
    }
    return results;
  }

  /// Builds a Cloudinary delivery URL for [publicId] with optional
  /// transformations and optimization, e.g. resizing (`w_`, `h_`, `c_`),
  /// quality (`q_auto`) and forced output format (`f_webp`, `f_jpg`).
  ///
  /// Omitting every transformation returns the asset's original URL.
  String buildUrl({
    required String publicId,
    int? width,
    int? height,
    int? quality,
    String? format,
    String crop = 'fill',
    String? transformation,
  }) {
    if (publicId.trim().isEmpty) {
      throw ArgumentError('publicId must not be empty');
    }

    final List<String> parts = <String>[];
    if (transformation != null && transformation.trim().isNotEmpty) {
      parts.add(transformation.trim());
    }
    if (width != null) parts.add('w_$width');
    if (height != null) parts.add('h_$height');
    if ((width != null || height != null) && crop.isNotEmpty) {
      parts.add('c_$crop');
    }
    if (quality != null) parts.add('q_$quality');
    if (format != null) parts.add('f_$format');

    final String segment = parts.isEmpty ? '' : '${parts.join(',')}/';
    final String extension = format == null ? '' : '.$format';
    return '${CloudinaryConfig.secureDeliveryUrl}/upload/$segment$publicId$extension';
  }

  // -----------------------------------------------------------------------
  // Deletion (trusted backend only)
  // -----------------------------------------------------------------------

  /// Deletes the Cloudinary asset [publicId] through the app's trusted
  /// backend, passing [idToken] (the caller's Firebase ID token) so the
  /// backend can authorize the request.
  ///
  /// Throws [CloudinaryException] with code `deletion-not-configured` when no
  /// deletion backend has been wired up — the client never attempts an
  /// unauthenticated deletion.
  Future<void> deleteImage({
    required String publicId,
    required String idToken,
  }) async {
    if (publicId.trim().isEmpty) {
      throw const CloudinaryException(
        userMessage: 'Cannot delete this image.',
        technicalMessage: 'Empty public id',
        code: 'invalid-public-id',
      );
    }

    final Future<void> Function(String, String)? deleteFn = _deleteImage;
    if (deleteFn == null) {
      throw CloudinaryException(
        userMessage: 'Image deletion is not configured.',
        technicalMessage:
            'No deletion backend is wired; set CLOUDINARY_DELETE_ENDPOINT '
            'and provide a deleteImage callback to CloudinaryService',
        code: 'deletion-not-configured',
      );
    }

    try {
      await deleteFn(publicId, idToken);
    } on CloudinaryException {
      rethrow;
    } catch (error) {
      throw CloudinaryException(
        userMessage: 'We couldn\'t delete the image. Please try again.',
        technicalMessage: 'Deletion backend call failed: $error',
        code: 'deletion-failed',
      );
    }
  }

  // -----------------------------------------------------------------------
  // Internal
  // -----------------------------------------------------------------------

  /// Streams [bytes] in chunks so [onProgress] can track the upload.
  Stream<List<int>> _chunkedStream(
    List<int> bytes,
    void Function(int sent, int total)? onProgress,
  ) async* {
    if (bytes.isEmpty) return;
    if (onProgress == null) {
      yield bytes;
      return;
    }
    int sent = 0;
    for (int start = 0; start < bytes.length; start += _chunkSize) {
      final int end = (start + _chunkSize).clamp(0, bytes.length);
      yield bytes.sublist(start, end);
      sent += end - start;
      onProgress(sent, bytes.length);
    }
  }

  void _validateFile(String fileName, int size) {
    if (fileName.trim().isEmpty) {
      throw CloudinaryException(
        userMessage: 'Please select a file to upload.',
        technicalMessage: 'Empty file name',
        code: 'empty-file-name',
      );
    }
    if (size == 0) {
      throw CloudinaryException(
        userMessage: '$fileName appears to be empty.',
        technicalMessage: 'Zero-byte file',
        code: 'empty-file',
      );
    }
    final String extension = fileName.contains('.')
        ? fileName.substring(fileName.lastIndexOf('.') + 1)
        : '';
    if (!CloudinaryConfig.isAllowedFormat(extension)) {
      throw CloudinaryException(
        userMessage:
            '$extension is not a supported image format. Use JPG, PNG, WEBP or SVG.',
        technicalMessage: 'Rejected extension: .$extension for $fileName',
        code: 'unsupported-format',
      );
    }
    if (size > CloudinaryConfig.maxFileSize) {
      throw CloudinaryException(
        userMessage:
            '$fileName is too large (maximum ${CloudinaryConfig.maxFileSize ~/ 1024 / 1024} MB).',
        technicalMessage:
            'File $fileName is $size bytes, limit ${CloudinaryConfig.maxFileSize}',
        code: 'file-too-large',
      );
    }
  }

  CloudinaryUploadResult _parseUploadResponse(String body) {
    final Map<String, dynamic> json;
    try {
      json = jsonDecode(body) as Map<String, dynamic>;
    } catch (error) {
      throw CloudinaryException(
        userMessage: ErrorMessages.uploadImage,
        technicalMessage: 'Cloudinary returned an unreadable response: $error',
        code: 'malformed-response',
      );
    }

    final String publicId = trimmedOrNull(json['public_id']) ?? '';
    final String secureUrl = trimmedOrNull(json['secure_url']) ?? '';
    if (publicId.isEmpty || secureUrl.isEmpty) {
      throw CloudinaryException(
        userMessage: ErrorMessages.uploadImage,
        technicalMessage:
            'Cloudinary response missing public_id or secure_url: $body',
        code: 'incomplete-response',
      );
    }

    return CloudinaryUploadResult(
      publicId: publicId,
      secureUrl: secureUrl,
      format: trimmedOrNull(json['format']) ?? '',
      width: intFrom(json['width']),
      height: intFrom(json['height']),
      resourceType: trimmedOrNull(json['resource_type']) ?? 'image',
      bytes: intFrom(json['bytes']),
      url: trimmedOrNull(json['url']),
    );
  }

  dynamic _tryJsonDecode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}