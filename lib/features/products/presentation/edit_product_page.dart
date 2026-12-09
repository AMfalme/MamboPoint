import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Screen for editing an existing product.
class EditProductPage extends ConsumerStatefulWidget {
  const EditProductPage({
    required this.product,
    required this.onProductUpdated,
    Key? key,
  }) : super(key: key);

  final Product product;
  final VoidCallback onProductUpdated;

  @override
  ConsumerState<EditProductPage> createState() => _EditProductPageState();
}

class _EditProductPageState extends ConsumerState<EditProductPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _purchasePriceController;
  late final TextEditingController _sellingPriceController;
  String? _selectedCategoryId;
  late List<String> _availableCategoryIds;
  bool _isActive = true;
  bool _isImageUpdating = false;
  CloudinaryUploadResult? _uploadResult;
  String? _existingImagePublicId;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    _loadCategories();
  }

  void _initializeControllers() {
    _nameController = TextEditingController(text: widget.product.name);
    _descriptionController =
        TextEditingController(text: widget.product.description ?? '');
    _skuController = TextEditingController(text: widget.product.sku);
    _barcodeController =
        widget.product.barcode != null
            ? TextEditingController(text: widget.product.barcode!)
            : TextEditingController();
    _purchasePriceController =
        TextEditingController(text: widget.product.purchasePrice.toStringAsFixed(2));
    _sellingPriceController =
        TextEditingController(text: widget.product.sellingPrice.toStringAsFixed(2));
    _selectedCategoryId = widget.product.categoryId;
_availableCategoryIds =
        widget.product.categoryId != null
            ? [widget.product.categoryId!]
            : [];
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
      // Keep existing category if still available, otherwise use first
      _selectedCategoryId = _availableCategoryIds.contains(_selectedCategoryId!)
          ? _selectedCategoryId
          : _availableCategoryIds.isNotEmpty
              ? _availableCategoryIds.first
              : null;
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
    // For now, just update the existing image. 
    // In a full implementation, would pick a new image from device.
    setState(() => _isImageUpdating = true);
    // Simulate - in full implementation, would upload new image
    setState(() => _isImageUpdating = false);
    AppSnack.info(context, 'Image update not yet implemented - keeping existing image');
  }

  Future<void> _submit() async {
    if (!_validateAndSave()) return;

    final businessId = ref.watch(requireBusinessIdProvider);
    if (businessId == null || businessId.isEmpty) {
      AppSnack.error(context, 'Please sign in to manage products');
      return;
    }

    final product = widget.product.copyWith(
      name: _nameController.text.trim(),
      sku: _skuController.text.trim(),
      barcode: _barcodeController.text.isNotEmpty
          ? _barcodeController.text.trim()
          : null,
      categoryId: _selectedCategoryId,
      categoryName:
          _availableCategoryIds.isNotEmpty && _selectedCategoryId != null
              ? _availableCategoryIds.first
              : null,
      description: _descriptionController.text.trim(),
      purchasePrice: double.parse(_purchasePriceController.text),
      sellingPrice: double.parse(_sellingPriceController.text),
      isActive: _isActive,
      imagePublicId: _existingImagePublicId ?? widget.product.imagePublicId,
      imageUrl: widget.product.imageUrl,
      imageFormat: widget.product.imageFormat,
      imageWidth: widget.product.imageWidth,
      imageHeight: widget.product.imageHeight,
      imageResourceType: widget.product.imageResourceType,
    );

    // Trigger a refresh in the product list provider
    ref.read(productListProvider.notifier).refresh();

    // Notify caller and close page
    widget.onProductUpdated();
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
        title: const Text('Edit Product'),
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
                validator: (value) =>
                    value?.trim().isEmpty == true ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _skuController,
                decoration: const InputDecoration(
                  labelText: 'SKU',
                  border: OutlineInputBorder(),
                  helperText: 'Required (unique within the business)',
                ),
                validator: (value) =>
                    value?.trim().isEmpty == true ? 'Required' : null,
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
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text(_availableCategoryIds.isNotEmpty
                          ? 'Loading...'
                          : ''),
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
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (value) {
                        if (value?.trim().isEmpty == true)
                          return 'Required';
                        if (double.tryParse(value!) == null)
                          return 'Invalid number';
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
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (value) {
                        if (value?.trim().isEmpty == true)
                          return 'Required';
                        if (double.tryParse(value!) == null) return 'Invalid number';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Initial Stock', style: TextStyle(fontWeight: FontWeight.w600)),
              // Stock quantity is read-only; user adds stock via Stock Management
              Text(
                'Current: ${widget.product.stockQuantity}',
                style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
              ),
              const SizedBox(height: 16),
              const Text('Product Image', style: TextStyle(fontWeight: FontWeight.w600)),
              _isImageUpdating
                  ? const SkeletonBox(width: double.infinity, height: 180)
                  : widget.product.imageUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            widget.product.imageUrl!,
                            width: double.infinity,
                            height: 180,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const SizedBox(
                          width: double.infinity,
                          height: 180,
                          child: Center(
                            child: Text('No image'),
                          ),
                        ),
              const SizedBox(height: 8),
              if (_isImageUpdating)
                const Text('Updating image...', style: TextStyle(fontSize: 12))
              else
                OutlinedButton.icon(
                  onPressed: _pickAndUploadImage,
                  icon: const Icon(Icons.upload),
                  label: const Text('Replace Product Image'),
                ),
              const SizedBox(height: 8),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isImageUpdating ? null : _submit,
                child: _isImageUpdating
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
