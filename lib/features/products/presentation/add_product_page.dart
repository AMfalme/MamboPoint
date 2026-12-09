import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/cloudinary_config.dart';
import '../../../core/constants/units.dart';
import '../../../core/layout/app_shell.dart';
import '../../../core/navigation/app_destination.dart';
import '../../../core/providers/cloudinary_provider.dart';
import '../../../core/services/cloudinary_service.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

class AddProductPage extends ConsumerStatefulWidget {
  const AddProductPage({
    super.key,
    this.onProductAdded,
    this.onSelectDestination,
  });

  final VoidCallback? onProductAdded;
  final ValueChanged<AppDestination>? onSelectDestination;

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
  bool _isLoadingCategories = true;
  bool _isUploading = false;
  bool _isSaving = false;

  int _initialStockQuantity = 0;
  int _lowStockThreshold = 5;

  String? _imageFileName;
  List<int> _imageBytes = [];

  CloudinaryUploadResult? _uploadResult;

  @override
  void initState() {
    super.initState();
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
    try {
      final businessId = ref.read(requireBusinessIdProvider);

      if (businessId == null || businessId.isEmpty) {
        if (mounted) {
          setState(() => _isLoadingCategories = false);
        }
        return;
      }

      final categories = await ref
          .read(categoryRepositoryProvider)
          .fetchCategories(
            businessId: businessId,
            includeInactive: false,
          );

      if (!mounted) return;

      setState(() {
        _availableCategoryIds = categories.map((c) => c.id).toList();
        _availableCategoryNames = categories.map((c) => c.name).toList();

        _selectedCategoryId = _availableCategoryIds.isNotEmpty
            ? _availableCategoryIds.first
            : null;

        _isLoadingCategories = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoadingCategories = false);

      AppSnack.error(
        context,
        'Failed to load categories: $e',
      );
    }
  }

  bool _validateAndSave() {
    return _formKey.currentState?.validate() ?? false;
  }

  Future<void> _pickAndUploadImage() async {
    if (_imageBytes.isEmpty) {
      AppSnack.error(context, 'Please select an image first');
      return;
    }

    setState(() => _isUploading = true);

    try {
      final businessId = ref.read(requireBusinessIdProvider);

      if (businessId == null || businessId.isEmpty) {
        throw Exception('Business information is unavailable.');
      }

      final folder = CloudinaryConfig.productFolder(
        businessId: businessId,
      );

      final result = await ref.read(cloudinaryServiceProvider).uploadImage(
            bytes: _imageBytes,
            fileName: _imageFileName ?? 'product.jpg',
            folder: folder,
          );

      if (!mounted) return;

      setState(() {
        _uploadResult = result;
        _isUploading = false;
      });

      AppSnack.success(
        context,
        'Image uploaded successfully',
      );
    } on CloudinaryException catch (e) {
      if (!mounted) return;

      setState(() => _isUploading = false);

      AppSnack.error(context, e.userMessage);
    } catch (e) {
      if (!mounted) return;

      setState(() => _isUploading = false);

      AppSnack.error(
        context,
        'Failed to upload image: $e',
      );
    }
  }

  Future<void> _submit() async {
    if (_isSaving || _isUploading) return;

    if (!_validateAndSave()) return;

    final businessId = ref.read(requireBusinessIdProvider);

    if (businessId == null || businessId.isEmpty) {
      AppSnack.error(
        context,
        'Business information is unavailable.',
      );
      return;
    }

    if (_availableCategoryIds.isNotEmpty &&
        (_selectedCategoryId == null ||
            !_availableCategoryIds.contains(_selectedCategoryId))) {
      AppSnack.error(
        context,
        'Please select a valid category',
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final imageUrl = _uploadResult?.secureUrl ?? '';
      final imagePublicId = _uploadResult?.publicId ?? '';

      final selectedCategoryIndex = _selectedCategoryId == null
          ? -1
          : _availableCategoryIds.indexOf(_selectedCategoryId!);

      final product = Product(
        id: '',
        name: _nameController.text.trim(),
        sku: _skuController.text.trim(),
        barcode: _barcodeController.text.trim().isNotEmpty
            ? _barcodeController.text.trim()
            : null,
        categoryId: _selectedCategoryId,
        categoryName: selectedCategoryIndex >= 0
            ? _availableCategoryNames[selectedCategoryIndex]
            : null,
        description: _descriptionController.text.trim(),
        unit: ProductUnits.packet,
        purchasePrice: double.parse(
          _purchasePriceController.text.trim(),
        ),
        sellingPrice: double.parse(
          _sellingPriceController.text.trim(),
        ),
        stockQuantity: _initialStockQuantity,
        lowStockThreshold: _lowStockThreshold,
        imageUrl: imageUrl.isNotEmpty ? imageUrl : null,
        imagePublicId: imagePublicId.isNotEmpty ? imagePublicId : null,
        imageFormat: _uploadResult?.format,
        imageWidth: _uploadResult?.width,
        imageHeight: _uploadResult?.height,
        imageResourceType: _uploadResult?.resourceType ?? 'image',
        isActive: _isActive,
        createdAt: null,
        updatedAt: null,
        createdBy: null,
        updatedBy: null,
        nameTokens: [],
      );

      // Temporary audit identity until authentication is implemented.
      const String developmentUid = 'development';

      // Persist product and Cloudinary metadata to Firestore.
      final productId = await ref.read(productWriterProvider).createProduct(
            businessId: businessId,
            product: product,
            createdBy: developmentUid,
          );

      // Refresh the product list so the new product appears immediately.
      await ref.read(productListProvider.notifier).refresh();

      if (!mounted) return;

      AppSnack.success(
        context,
        'Product saved successfully',
      );

      widget.onProductAdded?.call();

      Navigator.of(context).maybePop();
    } catch (e) {
      if (!mounted) return;

      AppSnack.error(
        context,
        'Unable to save product: $e',
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    String? helperText,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        border: const OutlineInputBorder(),
      ),
      validator: validator,
    );
  }

  Widget _buildProductDetails() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionTitle('Product Information'),

            _buildTextField(
              label: 'Product Name',
              controller: _nameController,
              helperText: 'Required',
              validator: (value) =>
                  value?.trim().isEmpty == true ? 'Required' : null,
            ),

            const SizedBox(height: 16),

            _buildTextField(
              label: 'SKU',
              controller: _skuController,
              helperText: 'Required (unique within the business)',
              validator: (value) =>
                  value?.trim().isEmpty == true ? 'Required' : null,
            ),

            const SizedBox(height: 16),

            _buildTextField(
              label: 'Barcode',
              controller: _barcodeController,
              helperText: 'Optional',
              keyboardType: TextInputType.number,
            ),

            const SizedBox(height: 16),

            _buildTextField(
              label: 'Description',
              controller: _descriptionController,
              helperText: 'Optional',
              maxLines: 3,
            ),

            const SizedBox(height: 16),

            if (_isLoadingCategories)
              const LinearProgressIndicator()
            else if (_availableCategoryIds.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                items: List.generate(
                  _availableCategoryIds.length,
                  (index) => DropdownMenuItem<String>(
                    value: _availableCategoryIds[index],
                    child: Text(_availableCategoryNames[index]),
                  ),
                ),
                onChanged: (value) {
                  setState(() => _selectedCategoryId = value);
                },
                validator: (value) =>
                    value == null ? 'Please select a category' : null,
              )
            else
              const Text(
                'No categories available. Create a category first.',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPricingSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionTitle('Pricing'),

            LayoutBuilder(
              builder: (context, constraints) {
                final purchaseField = _buildTextField(
                  label: 'Purchase Price',
                  controller: _purchasePriceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  helperText: 'e.g. 80',
                  validator: (value) {
                    if (value?.trim().isEmpty == true) {
                      return 'Required';
                    }

                    final price = double.tryParse(value!.trim());

                    if (price == null) return 'Invalid number';

                    if (price < 0) return 'Cannot be negative';

                    return null;
                  },
                );

                final sellingField = _buildTextField(
                  label: 'Selling Price',
                  controller: _sellingPriceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  helperText: 'e.g. 120',
                  validator: (value) {
                    if (value?.trim().isEmpty == true) {
                      return 'Required';
                    }

                    final price = double.tryParse(value!.trim());

                    if (price == null) return 'Invalid number';

                    if (price < 0) return 'Cannot be negative';

                    return null;
                  },
                );

                if (constraints.maxWidth < 600) {
                  return Column(
                    children: [
                      purchaseField,
                      const SizedBox(height: 16),
                      sellingField,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: purchaseField),
                    const SizedBox(width: 16),
                    Expanded(child: sellingField),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStockSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionTitle('Inventory'),

            DropdownButtonFormField<int>(
              initialValue: _initialStockQuantity,
              decoration: const InputDecoration(
                labelText: 'Initial Stock Quantity',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 0, child: Text('0')),
                DropdownMenuItem(value: 1, child: Text('1')),
                DropdownMenuItem(value: 5, child: Text('5')),
                DropdownMenuItem(value: 10, child: Text('10')),
              ],
              onChanged: (value) {
                setState(() => _initialStockQuantity = value ?? 0);
              },
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<int>(
              initialValue: _lowStockThreshold,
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
              onChanged: (value) {
                setState(() => _lowStockThreshold = value ?? 5);
              },
            ),

            const SizedBox(height: 16),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active Product'),
              subtitle: const Text(
                'Make this product available for sale.',
              ),
              value: _isActive,
              onChanged: (value) {
                setState(() => _isActive = value);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionTitle('Product Image'),

            if (_isUploading)
              const SkeletonBox(
                width: double.infinity,
                height: 180,
              )
            else if (_imageBytes.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  Uint8List.fromList(_imageBytes),
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                height: 150,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.image_outlined, size: 36),
                      SizedBox(height: 8),
                      Text('No product image selected'),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _isUploading ? null : _pickAndUploadImage,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Upload Product Image'),
            ),

            if (_uploadResult != null) ...[
              const SizedBox(height: 12),
              Text('Format: ${_uploadResult!.format}'),
              Text('Public ID: ${_uploadResult!.publicId}'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPageHeader(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add Product',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Create and configure a new product.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),

        OutlinedButton(
          onPressed: _isSaving || _isUploading
              ? null
              : () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),

        const SizedBox(width: 8),

        FilledButton.icon(
          onPressed: _isSaving || _isUploading ? null : _submit,
          icon: _isSaving
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_isSaving ? 'Saving...' : 'Save Product'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentDestination: AppDestination.products,
      onDestinationSelected: widget.onSelectDestination,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildPageHeader(context),

          const SizedBox(height: 20),

          Expanded(
            child: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildProductDetails(),

                        const SizedBox(height: 16),

                        _buildPricingSection(),

                        const SizedBox(height: 16),

                        _buildStockSection(),

                        const SizedBox(height: 16),

                        _buildImageSection(),

                        const SizedBox(height: 24),

                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: _isSaving || _isUploading
                                ? null
                                : _submit,
                            icon: const Icon(Icons.save_outlined),
                            label: const Text('Save Product'),
                          ),
                        ),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}