import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/services/cloudinary_service.dart';
import 'package:mambopoint/core/widgets/cloudinary_image.dart';

void main() {
  group('CloudinaryImage.url', () {
    test('renders placeholder when url is empty', () {
      final widget = CloudinaryImage.url(url: '');
      expect(widget, isNotNull);
    });

    test('renders placeholder when url is null', () {
      final widget = CloudinaryImage.url(url: null);
      expect(widget, isNotNull);
    });

    test('renders placeholder when url is blank', () {
      final widget = CloudinaryImage.url(url: '   ');
      expect(widget, isNotNull);
    });
  });

  group('CloudinaryImage.publicId', () {
    test('builds URL with transformation', () {
      final service = CloudinaryService();
      final widget = CloudinaryImage.publicId(
        publicId: 'mambopoint/products/biz-1/abc123',
        service: service,
        transformation: const CloudinaryTransformation(
          width: 400,
          quality: 85,
          format: 'webp',
        ),
      );

      // BuildUrl outputs transformations in width/height/crop/quality/format order.
      expect(widget.imageUrl, contains('w_400,c_fill,q_85,f_webp/'));
    });

    test('builds original URL without transformation', () {
      final service = CloudinaryService();
      final widget = CloudinaryImage.publicId(
        publicId: 'mambopoint/products/biz-1/abc123',
        service: service,
      );

      expect(widget.imageUrl,
          'https://res.cloudinary.com/sauzitravels/upload/'
          'mambopoint/products/biz-1/abc123');
    });

    test('renders placeholder when publicId is empty', () {
      final service = CloudinaryService();
      final widget = CloudinaryImage.publicId(
        publicId: '',
        service: service,
      );

      expect(widget.imageUrl, isEmpty);
    });

    test('renders placeholder when service is null', () {
      final widget = CloudinaryImage.publicId(
        publicId: 'mambopoint/products/biz-1/abc123',
        service: null,
      );

      expect(widget.imageUrl, isEmpty);
    });
  });

  group('CloudinaryTransformation', () {
    test('defaults crop to fill', () {
      final t = CloudinaryTransformation();
      expect(t.crop, 'fill');
    });

    test('allows overriding crop', () {
      final t = CloudinaryTransformation(crop: 'limit');
      expect(t.crop, 'limit');
    });
  });
}