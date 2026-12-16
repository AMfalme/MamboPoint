// Widget + unit tests for product management (Add / Edit / Delete).
//
// Firebase, Cloudinary and the platform image picker are faked at the
// provider/platform boundary, so these tests verify the selection ->
// preview -> upload -> Firestore-write *contract* (which objects are
// called, with what business id / uid / metadata, and that a failed
// upload writes nothing) without any live backend.

import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mambopoint/core/providers/cloudinary_provider.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/services/cloudinary_service.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/products/data/category_repository.dart';
import 'package:mambopoint/features/products/data/product_reader.dart';
import 'package:mambopoint/features/products/data/product_writer.dart';
import 'package:mambopoint/features/products/domain/product_filter.dart';
import 'package:mambopoint/features/products/presentation/add_product_page.dart';
import 'package:mambopoint/features/products/presentation/edit_product_page.dart';
import 'package:mambopoint/features/products/presentation/widgets/product_table.dart';
import 'package:mambopoint/features/products/providers/category_providers.dart';
import 'package:mambopoint/features/products/providers/product_list_provider.dart';
import 'package:mambopoint/models/category.dart';
import 'package:mambopoint/models/product.dart';
import 'package:mambopoint/models/user_role.dart';

/// 1x1 transparent PNG.
final Uint8List _pngBytes = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

const String _businessId = 'biz-owner-a';
const String _uid = 'owner-uid-1';

class _FakeUser implements User {
  _FakeUser(this._uid);

  final String _uid;

  @override
  String get uid => _uid;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// Records every write.
class _FakeWriter implements ProductWriter {
  Product? createdProduct;
  String? createdBusinessId;
  String? createdBy;
  Product? updatedProduct;
  String? updatedBusinessId;
  String? updatedBy;
  String? deletedBusinessId;
  String? deletedProductId;
  String? deletedBy;

  @override
  Future<String> createProduct({
    required String businessId,
    required Product product,
    required String createdBy,
  }) async {
    createdBusinessId = businessId;
    createdProduct = product;
    this.createdBy = createdBy;
    return 'new-product-id';
  }

  @override
  Future<void> updateProduct({
    required String businessId,
    required Product product,
    required String updatedBy,
  }) async {
    updatedBusinessId = businessId;
    updatedProduct = product;
    this.updatedBy = updatedBy;
  }

  @override
  Future<void> deleteProduct({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {
    deletedBusinessId = businessId;
    deletedProductId = productId;
    deletedBy = updatedBy;
  }
}

/// Records uploads; can be made to fail once.
class _FakeCloudinaryUploads {
  int calls = 0;
  String? lastFolder;
  String? lastFileName;
  List<int>? lastBytes;
  bool failNext = false;

  CloudinaryUploadResult get cannedResult => const CloudinaryUploadResult(
    publicId: 'mambopoint/products/biz-owner-a/abc123',
    secureUrl:
        'https://res.cloudinary.com/sauzitravels/image/upload/'
        'mambopoint/products/biz-owner-a/abc123.png',
    format: 'png',
    width: 800,
    height: 600,
    resourceType: 'image',
    bytes: 12345,
  );
}

class _FakeCloudinaryService extends CloudinaryService {
  _FakeCloudinaryService(this.recorder) : super();

  final _FakeCloudinaryUploads recorder;

  @override
  Future<CloudinaryUploadResult> uploadImage({
    required List<int> bytes,
    required String fileName,
    required String folder,
    String? publicId,
    void Function(int sent, int total)? onProgress,
  }) async {
    recorder.calls++;
    recorder.lastFolder = folder;
    recorder.lastFileName = fileName;
    recorder.lastBytes = bytes;
    if (recorder.failNext) {
      recorder.failNext = false;
      throw const CloudinaryException(
        userMessage: 'We could not upload the image. Please try again.',
        code: 'upload-failed',
      );
    }
    return recorder.cannedResult;
  }
}

/// In-memory categories for the forms.
class _FakeCategories implements CategoryRepository {
  String? lastBusinessId;

  @override
  Future<List<Category>> fetchCategories({
    required String businessId,
    bool includeInactive = false,
  }) async {
    lastBusinessId = businessId;
    return <Category>[
      Category(id: 'cat-1', name: 'Groceries'),
      Category(id: 'cat-2', name: 'Beverages'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _EmptyReader implements ProductReader {
  @override
  Future<ProductQueryResult> fetchProducts({
    required String businessId,
    required ProductFilter filter,
    Object? cursor,
    int limit = 50,
  }) async => ProductQueryResult.empty;

  @override
  @override
  Future<List<Product>> fetchPublicProducts({
    String? categoryId,
    int limit = 50,
  }) async => throw StateError('not used in this test');
  Future<void> toggleProductActive({
    required String businessId,
    required String productId,
    required String updatedBy,
  }) async {}
}

/// Platform picker stub: serves queued files per source.
class _FakePickerPlatform extends ImagePickerPlatform {
  XFile? galleryFile;
  XFile? cameraFile;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    return source == ImageSource.camera ? cameraFile : galleryFile;
  }
}

void main() {
  late _FakeWriter writer;
  late _FakeCloudinaryUploads uploads;
  late _FakeCategories categories;
  late _FakePickerPlatform pickerPlatform;

  setUp(() {
    writer = _FakeWriter();
    uploads = _FakeCloudinaryUploads();
    categories = _FakeCategories();
    pickerPlatform = _FakePickerPlatform();
    ImagePickerPlatform.instance = pickerPlatform;
  });

  List<Override> baseOverrides() => <Override>[
    productWriterProvider.overrideWithValue(writer),
    productReaderProvider.overrideWithValue(_EmptyReader()),
    cloudinaryServiceProvider.overrideWithValue(
      _FakeCloudinaryService(uploads),
    ),
    categoryRepositoryProvider.overrideWithValue(categories),
    requireBusinessIdProvider.overrideWithValue(_businessId),
    currentUserIdProvider.overrideWithValue(_uid),
    currentUserRoleProvider.overrideWithValue(UserRole.owner),
    authStateChangesProvider.overrideWithValue(
      AsyncValue<User?>.data(_FakeUser(_uid)),
    ),
  ];

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    List<Override> extra = const <Override>[],
  }) async {
    tester.view.physicalSize = const Size(1400, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[...baseOverrides(), ...extra],
        child: MaterialApp(theme: AppTheme.light(), home: page),
      ),
    );
    // Bounded pumps (not pumpAndSettle): these pages run perpetual
    // animations (progress indicators) that never settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Scrolls [finder] into view, then taps it. The long forms place the
  /// image section and save buttons below the fold at this viewport.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(finder.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Product editableProduct() => Product(
    id: 'prd-1',
    name: 'Fresh Tomatoes',
    sku: 'TOM-001',
    barcode: '616110100001',
    categoryId: 'cat-1',
    categoryName: 'Groceries',
    description: 'Ripe red tomatoes',
    unit: 'Kg',
    purchasePrice: 80,
    sellingPrice: 120,
    stockQuantity: 45,
    lowStockThreshold: 10,
    imageUrl: 'https://res.cloudinary.com/old.jpg',
    imagePublicId: 'mambopoint/products/biz-owner-a/old',
    imageFormat: 'jpg',
    imageWidth: 100,
    imageHeight: 100,
    imageResourceType: 'image',
    isActive: true,
    createdBy: _uid,
    updatedBy: _uid,
  );

  Future<void> fillAddForm(WidgetTester tester) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Product Name'),
      'Fresh Tomatoes',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'SKU'),
      'TOM-001',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Purchase Price'),
      '80',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Selling Price'),
      '120',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('shows image select + validation hint on Add', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester, const AddProductPage());

    expect(find.text('Select image'), findsOneWidget);
    expect(find.text('JPG, JPEG, PNG or WEBP · Maximum 5 MB'), findsOneWidget);
    expect(find.text('No product image selected'), findsOneWidget);
  });

  testWidgets('owner creates a product without an image', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester, const AddProductPage());
    await fillAddForm(tester);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Product'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(uploads.calls, 0);
    expect(writer.createdBusinessId, _businessId);
    expect(writer.createdBy, _uid);
    expect(writer.createdProduct?.name, 'Fresh Tomatoes');
    expect(writer.createdProduct?.sku, 'TOM-001');
    expect(writer.createdProduct?.categoryId, 'cat-1');
    expect(writer.createdProduct?.categoryName, 'Groceries');
    expect(writer.createdProduct?.imageUrl, isNull);
    expect(writer.createdProduct?.imagePublicId, isNull);
    expect(categories.lastBusinessId, _businessId);
  });

  testWidgets('picked image is previewed, uploaded on save, metadata saved', (
    WidgetTester tester,
  ) async {
    pickerPlatform.galleryFile = XFile.fromData(
      _pngBytes,
      name: 'tomatoes.png',
      path: '/tmp/tomatoes.png',
      mimeType: 'image/png',
    );

    await pumpPage(tester, const AddProductPage());
    await fillAddForm(tester);

    await tapVisible(tester, find.text('Select image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Preview + file name shown, but nothing uploaded yet.
    expect(find.text('tomatoes.png'), findsOneWidget);
    expect(find.text('Remove selected'), findsOneWidget);
    expect(uploads.calls, 0);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Product'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(uploads.calls, 1);
    expect(uploads.lastFolder, 'mambopoint/products/biz-owner-a');
    expect(uploads.lastFileName, 'tomatoes.png');
    expect(writer.createdProduct?.imageUrl, contains('abc123.png'));
    expect(
      writer.createdProduct?.imagePublicId,
      'mambopoint/products/biz-owner-a/abc123',
    );
    expect(writer.createdProduct?.imageFormat, 'png');
    expect(writer.createdProduct?.imageWidth, 800);
    expect(writer.createdProduct?.imageHeight, 600);
    expect(writer.createdProduct?.imageResourceType, 'image');
  });

  testWidgets('upload failure creates no product and keeps the form', (
    WidgetTester tester,
  ) async {
    pickerPlatform.galleryFile = XFile.fromData(
      _pngBytes,
      name: 'tomatoes.png',
      path: '/tmp/tomatoes.png',
      mimeType: 'image/png',
    );
    uploads.failNext = true;

    await pumpPage(tester, const AddProductPage());
    await fillAddForm(tester);

    await tapVisible(tester, find.text('Select image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Product'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(uploads.calls, 1);
    expect(writer.createdProduct, isNull);
    expect(find.byType(AddProductPage), findsOneWidget);
  });

  testWidgets('oversized image is rejected before preview', (
    WidgetTester tester,
  ) async {
    final Uint8List big = Uint8List(5 * 1024 * 1024 + 1);
    pickerPlatform.galleryFile = XFile.fromData(
      big,
      name: 'huge.jpg',
      mimeType: 'image/jpeg',
    );

    await pumpPage(tester, const AddProductPage());

    await tapVisible(tester, find.text('Select image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('too large'), findsWidgets);
    expect(find.text('huge.jpg'), findsNothing);
    expect(uploads.calls, 0);
  });

  testWidgets('unsupported format is rejected', (WidgetTester tester) async {
    pickerPlatform.galleryFile = XFile.fromData(
      _pngBytes,
      name: 'notes.txt',
      mimeType: 'text/plain',
    );

    await pumpPage(tester, const AddProductPage());

    await tapVisible(tester, find.text('Select image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('Only JPG'), findsWidgets);
    expect(uploads.calls, 0);
  });

  testWidgets('removing a picked image clears it before save', (
    WidgetTester tester,
  ) async {
    pickerPlatform.galleryFile = XFile.fromData(
      _pngBytes,
      name: 'tomatoes.png',
      path: '/tmp/tomatoes.png',
      mimeType: 'image/png',
    );

    await pumpPage(tester, const AddProductPage());
    await fillAddForm(tester);

    await tapVisible(tester, find.text('Select image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('tomatoes.png'), findsOneWidget);

    await tapVisible(tester, find.text('Remove selected'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('tomatoes.png'), findsNothing);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Product'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(uploads.calls, 0);
    expect(writer.createdProduct?.imageUrl, isNull);
  });

  testWidgets('edit persists changed details under the active business', (
    WidgetTester tester,
  ) async {
    await pumpPage(
      tester,
      EditProductPage(product: editableProduct(), onProductUpdated: () {}),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Selling Price'),
      '150',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(uploads.calls, 0);
    expect(writer.updatedBusinessId, _businessId);
    expect(writer.updatedBy, _uid);
    expect(writer.updatedProduct?.id, 'prd-1');
    expect(writer.updatedProduct?.sellingPrice, 150);
    // Untouched image metadata is preserved.
    expect(writer.updatedProduct?.imagePublicId, contains('old'));
    expect(writer.updatedProduct?.categoryName, 'Groceries');
    // Audit identity of the creator is preserved for the update rule.
    expect(writer.updatedProduct?.createdBy, _uid);
  });

  testWidgets('edit replaces the image: new upload metadata saved', (
    WidgetTester tester,
  ) async {
    pickerPlatform.galleryFile = XFile.fromData(
      _pngBytes,
      name: 'new-photo.png',
      path: '/tmp/new-photo.png',
      mimeType: 'image/png',
    );

    await pumpPage(
      tester,
      EditProductPage(product: editableProduct(), onProductUpdated: () {}),
    );

    expect(find.text('Replace image'), findsWidgets);

    await tapVisible(tester, find.text('Replace image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('new-photo.png'), findsOneWidget);
    expect(uploads.calls, 0);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(uploads.calls, 1);
    expect(uploads.lastFolder, 'mambopoint/products/biz-owner-a');
    expect(writer.updatedProduct?.imagePublicId, contains('abc123'));
    expect(writer.updatedProduct?.imageFormat, 'png');
    expect(writer.updatedProduct?.imageWidth, 800);
  });

  testWidgets('edit can remove the existing image', (
    WidgetTester tester,
  ) async {
    await pumpPage(
      tester,
      EditProductPage(product: editableProduct(), onProductUpdated: () {}),
    );

    await tapVisible(tester, find.text('Remove image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Restore image'), findsOneWidget);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(writer.updatedProduct, isNotNull);
    expect(writer.updatedProduct?.imageUrl, isNull);
    expect(writer.updatedProduct?.imagePublicId, isNull);
    expect(writer.updatedProduct?.imageFormat, isNull);
    expect(writer.updatedProduct?.imageWidth, isNull);
    expect(uploads.calls, 0);
  });

  testWidgets('edit image upload failure writes nothing', (
    WidgetTester tester,
  ) async {
    pickerPlatform.galleryFile = XFile.fromData(
      _pngBytes,
      name: 'new-photo.png',
      path: '/tmp/new-photo.png',
      mimeType: 'image/png',
    );
    uploads.failNext = true;

    await pumpPage(
      tester,
      EditProductPage(product: editableProduct(), onProductUpdated: () {}),
    );

    await tapVisible(tester, find.text('Replace image'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save Changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(writer.updatedProduct, isNull);
    expect(find.byType(EditProductPage), findsOneWidget);
  });

  testWidgets('delete menu entry is hidden without manage permission', (
    WidgetTester tester,
  ) async {
    bool deleteTapped = false;

    await pumpPage(
      tester,
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ProductTable(
            products: <Product>[editableProduct()],
            canManage: false,
            onView: (_) {},
            onEdit: (_) {},
            onToggleActive: (_) {},
            onDelete: (_) => deleteTapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Delete'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    expect(deleteTapped, isFalse);
  });

  testWidgets('delete menu entry appears for managers', (
    WidgetTester tester,
  ) async {
    Product? deleted;

    await pumpPage(
      tester,
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ProductTable(
            products: <Product>[editableProduct()],
            canManage: true,
            onView: (_) {},
            onEdit: (_) {},
            onToggleActive: (_) {},
            onDelete: (Product p) => deleted = p,
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(deleted?.id, 'prd-1');
  });
}
