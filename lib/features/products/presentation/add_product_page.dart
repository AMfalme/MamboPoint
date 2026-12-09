import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:typed_data';

import '../../../core/constants/units.dart';
import '../../../core/config/cloudinary_config.dart';
import '../../../core/providers/cloudinary_provider.dart';
import '../../../core/services/cloudinary_service.dart';
import '../../../core/widgets/cloudinary_image.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../domain/product_filter.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

class AddProductPage extends ConsumerStatefulWidget {
  const AddProductPage({super.key, this.onProductAdded});
  final VoidCallback? onProductAdded;
  @override
  ConsumerState<AddProductPage> createState() => _AddProductPageState();
}

class _AddProductPageState extends ConsumerState<AddProductPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  String? _selectedCategoryId;
  List<String> _availableCategoryIds = [];
  List<String> _availableCategoryNames = [];
  bool _isActive = true;
  int _initialStockQuantity = 0;
  int _lowStockThreshold = 5;
  String? _imageFileName;
    // Use List<int> instead of Uint8List to avoid dart:typed_data import issues
  List<int> _imageBytes = [];
  bool _isUploading = false;
  CloudinaryUploadResult? _uploadResult;

  @override
  void initState() {
    super.initState();
    evergreen();
  }

  void evergreen() {
    _loadCategories();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _purchasePriceController.dispose();
    _sellingPriceController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final businessId = ref.watch(requireBusinessIdProvider);
    if (businessId == null || businessId.isEmpty) return;
    final categories = await ref
        .read(categoryRepositoryProvider)
        .fetchCategories(businessId: businessId, includeInactive: false);
    setState(() {
      _availableCategoryIds = categories.map((c) => c.id).toList();
      _availableCategoryNames = categories.map((c) => c.name).toList();
      _selectedCategoryId = _availableCategoryIds.isNotEmpty ? _availableCategoryIds.first : null;
    });
  }

  bool _validateAndSave() {
    if (_nameController.text.trim().isEmpty) {
      AppSnack.error(context, 'Product name is required');
      return false;
    }
    if (_skuController.text.trim().isEmpty) {
      AppSnack.error(context, 'SKU is required');
      return false;
    }
    if (_purchasePriceController.text.trim().isEmpty ||
        double.tryParse(_purchasePriceController.text) == null) {
      AppSnack.error(context, 'Purchase price is required and must be a number');
      return false;
    }
    if (_sellingPriceController.text.trim().isEmpty ||
        double.tryParse(_sellingPriceController.text) == null) {
      AppSnack.error(context, 'Selling price is required and must be a number');
      return false;
    }
    return true;
  }

  Future<void> _pickAndUploadImage() async {
    if (_imageBytes.isEmpty) {
      AppSnack.error(context, 'Please select an image first');
      return;
    }
    setState(() => _isUploading = true);
    try {
      final folder = CloudinaryConfig.productFolder(businessId: ref.watch(requireBusinessIdProvider));
      final result = await ref.read(cloudinaryServiceProvider).uploadImage(
        bytes: _imageBytes,
        fileName: _imageFileName ?? 'product.jpg',
        folder: folder,
      );
      setState(() {
        _uploadResult = result;
        _isUploading = false;
      });
      AppSnack.success(context, 'Image uploaded successfully');
    } on CloudinaryException catch (e) {
      setState(() => _isUploading = false);
      AppSnack.error(context, e.userMessage);
    } catch (e) {
      setState(() => _isUploading = false);
      AppSnack.error(context, 'Failed to upload image: $e');
    }
  }

  Future<void> _submit() async {
    if (!_validateAndSave()) return;
    final businessId = ref.watch(requireBusinessIdProvider);
    if (businessId == null || businessId.isEmpty) {
      AppSnack.error(context, 'Please sign in to manage products');
      return;
    }
    final imageUrl = _uploadResult?.secureUrl ?? '';
    final imagePublicId = _uploadResult?.publicId ?? '';
    final product = Product(
      id: '',
      name: _nameController.text.trim(),
      sku: _skuController.text.trim(),
      barcode: _barcodeController.text.isNotEmpty ? _barcodeController.text.trim() : null,
      categoryId: _selectedCategoryId,
      categoryName: _selectedCategoryId != null &&
              _availableCategoryIds.contains(_selectedCategoryId)
          ? _availableCategoryNames[_availableCategoryIds.indexOf(_selectedCategoryId!)]
          : null,
      description: _descriptionController.text.trim(),
      unit: ProductUnits.packet,
      purchasePrice: double.parse(_purchasePriceController.text),
      sellingPrice: double.parse(_sellingPriceController.text),
      stockQuantity: _initialStockQuantity,
      lowStockThreshold: _lowStockThreshold,
      imageUrl: imageUrl.isNotEmpty ? imageUrl : null,
      imagePublicId: imagePublicId.isNotEmpty ? imagePublicId : null,
      imageFormat: _uploadResult?.format ?? null,
      imageWidth: _uploadResult?.width ?? null,
      imageHeight: _uploadResult?.height ?? null,
      imageResourceType: _uploadResult?.resourceType ?? 'image',
      isActive: _isActive,
      createdAt: null,
      updatedAt: null,
      createdBy: null,
      updatedBy: null,
      nameTokens: [],
    );
    AppSnack.success(context, 'Product draft saved (Firestore write pending)');
    widget.onProductAdded?.call();
    if (context.mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(canManageProductsProvider);
    final businessId = ref.watch(requireBusinessIdProvider);
    final theme = Theme.of(context);
    return Scaffold(
      drawer: _buildDrawer(context),
      appBar: AppBar(
        title: const Text('Add Product'),
        actions: [
          if (canManage) ...[
            TextButton(
              onPressed: _submit,
              child: const Text('Save'),
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Product Name', style: TextStyle(fontWeight: FontWeight.w600)),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Product Name',
                  border: OutlineInputBorder(),
                  helperText: 'Required',
                ),
                validator: (value) => value?.trim().isEmpty == true ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _skuController,
                decoration: const InputDecoration(
                  labelText: 'SKU',
                  border: OutlineInputBorder(),
                  helperText: 'Required (unique within the business)',
                ),
                validator: (value) => value?.trim().isEmpty == true ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _barcodeController,
                decoration: const InputDecoration(
                  labelText: 'Barcode',
                  border: OutlineInputBorder(),
                  helperText: 'Optional',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                  helperText: 'Optional',
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              if (_availableCategoryIds.isNotEmpty)
                DropdownButtonFormField<String>(
                  value: _selectedCategoryId,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: _availableCategoryIds.map((id) {
                    final index = _availableCategoryIds.indexOf(id);
                    final name = index >= 0 && index < _availableCategoryNames.length
                        ? _availableCategoryNames[index]
                        : id;
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text(name),
                    );
                  }).toList(),
                  onChanged: (String? newValue) {
                    setState(() => _selectedCategoryId = newValue);
                  },
                  validator: (value) => value == null ? 'Required' : null,
                )
              else
                const Padding(
                  padding: EdgeInsets.only(bottom: 8.0),
                  child: Text('No categories available. Create one first.'),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _purchasePriceController,
                      decoration: const InputDecoration(
                        labelText: 'Purchase Price',
                        border: OutlineInputBorder(),
                        helperText: 'e.g. 80',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (value) {
                        if (value?.trim().isEmpty == true) return 'Required';
                        if (double.tryParse(value!) == null) return 'Invalid number';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _sellingPriceController,
                      decoration: const InputDecoration(
                        labelText: 'Selling Price',
                        border: OutlineInputBorder(),
                        helperText: 'e.g. 120',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (value) {
                        if (value?.trim().isEmpty == true) return 'Required';
                        if (double.tryParse(value!) == null) return 'Invalid number';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Initial Stock', style: TextStyle(fontWeight: FontWeight.w600)),
              DropdownButtonFormField<int>(
                value: _initialStockQuantity,
                decoration: const InputDecoration(
                  labelText: 'Initial Quantity',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('0')),
                  DropdownMenuItem(value: 1, child: Text('1')),
                  DropdownMenuItem(value: 5, child: Text('5')),
                  DropdownMenuItem(value: 10, child: Text('10')),
                ],
                onChanged: (int? newValue) {
                  setState(() => _initialStockQuantity = newValue ?? 0);
                },
              ),
              const SizedBox(height: 16),
              const Text('Low Stock Threshold', style: TextStyle(fontWeight: FontWeight.w600)),
              DropdownButtonFormField<int>(
                value: _lowStockThreshold,
                decoration: const InputDecoration(
                  labelText: 'Low Stock Threshold',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1')),
                  DropdownMenuItem(value: 3, child: Text('3')),
                  DropdownMenuItem(value: 5, child: Text('5')),
                  DropdownMenuItem(value: 10, child: Text('10')),
                ],
                onChanged: (int? newValue) {
                  setState(() => _lowStockThreshold = newValue ?? 5);
                },
              ),
              const SizedBox(height: 16),
              const Text('Product Image', style: TextStyle(fontWeight: FontWeight.w600)),
              _isUploading
                  ? const SkeletonBox(width: double.infinity, height: 180)
                  : _imageBytes.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            Uint8List.fromList(_imageBytes),
                            width: double.infinity,
                            height: 180,
                            fit: BoxFit.cover,
                          ),
                        )
                      : OutlinedButton.icon(
                          onPressed: _pickAndUploadImage,
                          icon: const Icon(Icons.upload),
                          label: const Text('Upload Product Image'),
                        ),
              const SizedBox(height: 8),
              if (_uploadResult != null) ...[
                Text('Image format: ${_uploadResult!.format}', style: TextStyle(fontSize: 12)),
                Text('Public ID: ${_uploadResult?.publicId}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
const SizedBox(height: 24),              ElevatedButton(
                onPressed: _isUploading ? null : _submit,
                child: _isUploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save Product'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Drawer _buildDrawer(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor,
            ),
            child: const Text(
              'MamboPoint',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Dashboard'),
            onTap: () {
              // Navigate to dashboard
            },
          ),
          ListTile(
            leading: const Icon(Icons.inventory),
            title: const Text('Products'),
            onTap: () {
              // Navigate to products
            },
          ),
          ListTile(
            leading: const Icon(Icons.category),
            title: const Text('Categories'),
            onTap: () {
              // Navigate to categories
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Profile'),
            onTap: () {
              // Navigate to profile
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () {
              // Handle logout
            },
          ),
        ],
      ),
    );
  }
}
