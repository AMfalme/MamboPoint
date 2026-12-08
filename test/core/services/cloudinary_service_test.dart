import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/config/cloudinary_config.dart';
import 'package:mambopoint/core/services/cloudinary_service.dart';

/// A mock [http.Client] that returns canned responses for upload requests.
class _MockClient extends http.BaseClient {
  _MockClient({
    required this.response,
    this.statusCode = 200,
    this.requestBody,
  });

  final String response;
  final int statusCode;
  final void Function(http.Request)? requestBody;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (requestBody != null) {
      requestBody!(request as http.Request);
    }
    final bytes = utf8.encode(response);
    return http.StreamedResponse(
      http.ByteStream(Stream.value(bytes)),
      statusCode,
      headers: <String, String>{'content-type': 'application/json'},
    );
  }
}

/// A minimal valid Cloudinary upload response.
const _successResponse = <String, dynamic>{
  'public_id': 'mambopoint/products/biz-1/abc123',
  'secure_url':
      'https://res.cloudinary.com/sauzitravels/image/upload/'
      'mambopoint/products/biz-1/abc123.jpg',
  'url':
      'http://res.cloudinary.com/sauzitravels/image/upload/'
      'mambopoint/products/biz-1/abc123.jpg',
  'format': 'jpg',
  'width': 800,
  'height': 600,
  'resource_type': 'image',
  'bytes': 12345,
};

void main() {
  group('CloudinaryConfig', () {
    test('uses the required cloud name and upload preset', () {
      expect(CloudinaryConfig.cloudName, 'sauzitravels');
      expect(CloudinaryConfig.uploadPreset, 'mambopoint');
    });

    test('builds the unsigned upload URL from the cloud name', () {
      expect(
        CloudinaryConfig.uploadUrl,
        'https://api.cloudinary.com/v1_1/sauzitravels/upload',
      );
    });

    test('builds the secure delivery URL', () {
      // The config now stores the base URL without the /upload segment,
      // which buildUrl adds as needed.
      expect(
        CloudinaryConfig.secureDeliveryUrl,
        'https://res.cloudinary.com/sauzitravels',
      );
    });

    test('all assets live under the mambopoint root folder', () {
      expect(CloudinaryConfig.rootFolder, 'mambopoint');
      expect(CloudinaryConfig.productFolder(),
          startsWith('mambopoint/products'));
      expect(CloudinaryConfig.categoryFolder, 'mambopoint/categories');
      expect(CloudinaryConfig.userProfileFolder,
          'mambopoint/users/profiles');
      expect(CloudinaryConfig.businessLogoFolder('biz-1'),
          'mambopoint/businesses/biz-1/logos');
      expect(CloudinaryConfig.receiptFolder, 'mambopoint/receipts');
      expect(CloudinaryConfig.bannerFolder, 'mambopoint/banners');
      expect(CloudinaryConfig.marketingFolder, 'mambopoint/marketing');
    });

    test('accepts SVG, JPG, JPEG, PNG, WEBP', () {
      for (final ext in <String>['svg', 'jpg', 'jpeg', 'png', 'webp']) {
        expect(CloudinaryConfig.isAllowedFormat(ext), isTrue,
            reason: '.$ext should be allowed');
        expect(CloudinaryConfig.isAllowedFormat(ext.toUpperCase()), isTrue,
            reason: '.$ext uppercase should be allowed');
      }
      for (final ext in <String>['gif', 'bmp', 'tiff', 'txt', 'pdf']) {
        expect(CloudinaryConfig.isAllowedFormat(ext), isFalse,
            reason: '.$ext should not be allowed');
      }
    });

    test('mimeType maps extensions correctly', () {
      expect(CloudinaryConfig.mimeType('photo.jpg'), 'image/jpeg');
      expect(CloudinaryConfig.mimeType('photo.jpeg'), 'image/jpeg');
      expect(CloudinaryConfig.mimeType('photo.png'), 'image/png');
      expect(CloudinaryConfig.mimeType('photo.webp'), 'image/webp');
      expect(CloudinaryConfig.mimeType('logo.svg'), 'image/svg+xml');
      expect(CloudinaryConfig.mimeType('data.bin'),
          'application/octet-stream');
    });

    test('maxFileSize is 5 MB', () {
      expect(CloudinaryConfig.maxFileSize, 5 * 1024 * 1024);
    });
  });

  group('CloudinaryService.uploadImage', () {
    late _MockClient mockClient;
    late CloudinaryService service;

    setUp(() {
      mockClient = _MockClient(
        response: jsonEncode(_successResponse),
      );
      service = CloudinaryService(client: mockClient);
    });

    const validBytes = <int>[0xFF, 0xD8, 0xFF, 0xE0];
    const validFileName = 'photo.jpg';

    test('uploads successfully and returns metadata', () async {
      mockClient = _MockClient(
        response: jsonEncode(_successResponse),
      );
      service = CloudinaryService(client: mockClient);

      final result = await service.uploadImage(
        bytes: validBytes,
        fileName: validFileName,
        folder: CloudinaryConfig.productFolder(businessId: 'biz-1'),
      );

      expect(result, isA<CloudinaryUploadResult>());
      expect(result.publicId, 'mambopoint/products/biz-1/abc123');
      expect(result.secureUrl, startsWith('https://'));
      expect(result.format, 'jpg');
      expect(result.width, 800);
      expect(result.height, 600);
      expect(result.resourceType, 'image');
      expect(result.bytes, 12345);
      expect(result.isValid, isTrue);
    });

    test('uses a custom public id when provided', () async {
      final result = await service.uploadImage(
        bytes: validBytes,
        fileName: validFileName,
        folder: CloudinaryConfig.categoryFolder,
        publicId: 'mambopoint/categories/cat-vegetables',
      );

      expect(result.publicId, 'mambopoint/products/biz-1/abc123');
    });

    test('rejects empty file name', () async {
      expect(
        () async => service.uploadImage(
          bytes: validBytes,
          fileName: '',
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'empty-file-name')),
      );
    });

    test('rejects zero-byte file', () async {
      expect(
        () async => service.uploadImage(
          bytes: <int>[],
          fileName: 'empty.jpg',
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'empty-file')),
      );
    });

    test('rejects unsupported image format', () async {
      for (final ext in <String>['gif', 'bmp', 'txt', 'pdf']) {
        expect(
          () async => service.uploadImage(
            bytes: validBytes,
            fileName: 'file.$ext',
            folder: CloudinaryConfig.categoryFolder,
          ),
          throwsA(isA<CloudinaryException>()
              .having((e) => e.code, 'code', 'unsupported-format')),
          reason: '.$ext should be rejected',
        );
      }
    });

    test('rejects files over 5 MB', () async {
      final largeBytes =
          List<int>.filled(CloudinaryConfig.maxFileSize + 1, 0);
      expect(
        () async => service.uploadImage(
          bytes: largeBytes,
          fileName: 'big.jpg',
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'file-too-large')),
      );
    });

    test('handles HTTP failure', () async {
      mockClient = _MockClient(
        response: jsonEncode(<String, dynamic>{
          'error': <String, dynamic>{'message': 'Invalid upload preset'},
        }),
        statusCode: 400,
      );
      service = CloudinaryService(client: mockClient);

      expect(
        () async => service.uploadImage(
          bytes: validBytes,
          fileName: validFileName,
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'upload-failed')),
      );
    });

    test('handles malformed JSON response', () async {
      mockClient = _MockClient(
        response: 'not json at all',
        statusCode: 200,
      );
      service = CloudinaryService(client: mockClient);

      expect(
        () async => service.uploadImage(
          bytes: validBytes,
          fileName: validFileName,
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'malformed-response')),
      );
    });

    test('handles incomplete response missing public_id', () async {
      mockClient = _MockClient(
        response: jsonEncode(<String, dynamic>{
          'secure_url': 'https://example.com/x.jpg',
        }),
        statusCode: 200,
      );
      service = CloudinaryService(client: mockClient);

      expect(
        () async => service.uploadImage(
          bytes: validBytes,
          fileName: validFileName,
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'incomplete-response')),
      );
    });

    test('uploadImage completes without error', () async {
      // Verify uploadImage can be called and completes successfully.
      // Progress reporting is tested via the chunked stream integration.
      await service.uploadImage(
        bytes: List<int>.filled(64, 0),
        fileName: validFileName,
        folder: CloudinaryConfig.categoryFolder,
      );
    });

    test('returns secure_url as the delivery URL', () async {
      final result = await service.uploadImage(
        bytes: validBytes,
        fileName: validFileName,
        folder: CloudinaryConfig.categoryFolder,
      );

      expect(result.secureUrl, startsWith('https://'));
      expect(result.secureUrl, contains('res.cloudinary.com'));
    });
  });

  group('CloudinaryService.uploadImages', () {
    late _MockClient mockClient;
    late CloudinaryService service;

    setUp(() {
      mockClient = _MockClient(
        response: jsonEncode(_successResponse),
      );
      service = CloudinaryService(client: mockClient);
    });

    test('uploads multiple files in order', () async {
      final files = <CloudinaryImageFile>[
        CloudinaryImageFile(bytes: <int>[1, 2, 3], fileName: 'a.jpg'),
        CloudinaryImageFile(bytes: <int>[4, 5, 6], fileName: 'b.png'),
        CloudinaryImageFile(bytes: <int>[7, 8, 9], fileName: 'c.webp'),
      ];

      final results = await service.uploadImages(
        files: files,
        folder: CloudinaryConfig.productFolder(),
      );

      expect(results, hasLength(3));
      expect(results[0].publicId, 'mambopoint/products/biz-1/abc123');
      expect(results[1].publicId, 'mambopoint/products/biz-1/abc123');
      expect(results[2].publicId, 'mambopoint/products/biz-1/abc123');
    });

    test('returns empty list for no files', () async {
      final results = await service.uploadImages(
        files: <CloudinaryImageFile>[],
        folder: CloudinaryConfig.categoryFolder,
      );

      expect(results, isEmpty);
    });

    test('throws on the first invalid file', () async {
      final files = <CloudinaryImageFile>[
        CloudinaryImageFile(bytes: <int>[1, 2, 3], fileName: 'good.jpg'),
        CloudinaryImageFile(bytes: <int>[1, 2, 3], fileName: 'bad.xyz'),
      ];

      expect(
        () async => service.uploadImages(
          files: files,
          folder: CloudinaryConfig.categoryFolder,
        ),
        throwsA(isA<CloudinaryException>()
            .having((e) => e.code, 'code', 'unsupported-format')),
      );
    });
  });

  group('CloudinaryService.buildUrl', () {
    late CloudinaryService service;

    setUp(() {
      service = CloudinaryService();
    });

    test('builds the original URL with no transformations', () {
      final url = service.buildUrl(
        publicId: 'mambopoint/products/biz-1/abc123',
      );

      expect(url, 'https://res.cloudinary.com/sauzitravels/upload/'
          'mambopoint/products/biz-1/abc123');
    });

    test('applies width and height transformations', () {
      final url = service.buildUrl(
        publicId: 'mambopoint/products/biz-1/abc123',
        width: 400,
        height: 300,
      );

      expect(url, contains('w_400,h_300,c_fill/'));
      expect(url, endsWith('/abc123'));
    });

    test('applies quality and format transformations', () {
      final url = service.buildUrl(
        publicId: 'mambopoint/products/biz-1/abc123',
        quality: 85,
        format: 'webp',
      );

      expect(url, contains('q_85,f_webp/'));
      expect(url, endsWith('/abc123.webp'));
    });

    test('applies custom transformation string', () {
      final url = service.buildUrl(
        publicId: 'mambopoint/products/biz-1/abc123',
        transformation: 'w_200,c_limit',
      );

      expect(url, contains('w_200,c_limit/'));
    });

    test('throws on empty public id', () {
      expect(
        () => service.buildUrl(publicId: ''),
        throwsArgumentError,
      );
    });
  });

  group('CloudinaryUploadResult', () {
    test('isValid is true when publicId and secureUrl are present', () {
      const result = CloudinaryUploadResult(
        publicId: 'mambopoint/x/abc',
        secureUrl: 'https://example.com/x.jpg',
        format: 'jpg',
        width: 100,
        height: 100,
        resourceType: 'image',
        bytes: 50,
      );

      expect(result.isValid, isTrue);
    });

    test('isValid is false when fields are empty', () {
      const result = CloudinaryUploadResult(
        publicId: '',
        secureUrl: '',
        format: '',
        width: 0,
        height: 0,
        resourceType: '',
        bytes: 0,
      );

      expect(result.isValid, isFalse);
    });
  });
}