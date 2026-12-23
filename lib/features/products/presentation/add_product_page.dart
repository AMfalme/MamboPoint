import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/cloudinary_config.dart';
import '../../../core/constants/units.dart';
import '../../../core/layout/app_shell.dart';
import '../../../core/navigation/app_destination.dart';
import '../../../core/providers/cloudinary_provider.dart';
import '../../../core/services/cloudinary_service.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/utils/search_tokens.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';
import 'widgets/create_category_dialog.dart';
import 'widgets/product_image_field.dart';

class AddProductPage extends ConsumerStatefulWidget {
  const AddProductPage({super.key, this.onProductAdded, this.onSelectDestination});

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
  bool _isPublic = false;
  bool _isLoadingCategories = true;
  bool _isSaving = false;

  int _initialStockQuantity = 0;
  int _lowStockThreshold = 5;

  /// Locally picked image, uploaded at save time (not before), so a
  /// failed upload never creates a half-saved product and abandoned
  /// forms never orphan Cloudinary assets.
  PickedProductImage? _pickedImage;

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

  Future<void> _loadCategories({String? selectId}) async {
    try {
      final String businessId = ref.read(requireBusinessIdProvider);

      final categories = await ref
          .read(categoryRepositoryProvider)
          .fetchCategories(businessId: businessId, includeInactive: false);

      if (!mounted) return;

      setState(() {
        _availableCategoryIds = categories.map((c) => c.id).toList();
        _availableCategoryNames = categories.map((c) => c.name).toList();

        if (selectId != null && categories.any((c) => c.id == selectId)) {
          _selectedCategoryId = selectId;
        } else if (_availableCategoryIds.isNotEmpty) {
          _selectedCategoryId = _availableCategoryIds.first;
        }

        _isLoadingCategories = false;
      });
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'AddProductPage.loadCategories');
      if (!mounted) return;

      setState(() => _isLoadingCategories = false);

      AppSnack.error(
        context,
        mapError(error, fallbackMessage: ErrorMessages.loadCategories)
            .userMessage,
      );
    }
  }

  Future<void> _createCategory() async {
    final form = await showCreateCategoryDialog(context);
    if (form == null || !mounted) return;

    final String uid = ref.read(currentUserIdProvider) ?? '';
    if (uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }

    try {
      final String businessId = ref.read(requireBusinessIdProvider);
      final String categoryId = await ref
          .read(categoryRepositoryProvider)
          .createCategory(
            businessId: businessId,
            name: form.name,
            description: form.description,
            createdBy: uid,
          );

      // Refresh the list so the new category is selectable and selected.
      await _loadCategories(selectId: categoryId);
      if (!mounted) return;
      AppSnack.success(context, 'Category created');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'AddProductPage.createCategory');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(error, fallbackMessage: ErrorMessages.saveCategory)
            .userMessage,
      );
    }
  }

  bool _validateAndSave() {
    return _formKey.currentState?.validate() ?? false;
  }

  /// Uploads the picked image (if any) and returns its metadata.
  ///
  /// Called *before* the Firestore write during save: if the upload
  /// throws, no product is created and the form stays open for a retry.
  Future<CloudinaryUploadResult?> _uploadPickedImage(String businessId) async {
    final PickedProductImage? picked = _pickedImage;
    if (picked == null) return null;

    return ref.read(cloudinaryServiceProvider).uploadImage(
          bytes: picked.bytes,
          fileName: picked.fileName,
          folder: CloudinaryConfig.productFolder(businessId: businessId),
        );
  }

  Future<void> _submit() async {
    if (_isSaving) return;

    if (!_validateAndSave()) return;

    final String businessId = ref.read(requireBusinessIdProvider);
    final String? uid = ref.read(currentUserIdProvider);

    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }

    if (!ref.read(canManageProductsProvider)) {
      AppSnack.error(context, ErrorMessages.noPermission);
      return;
    }

    if (_availableCategoryIds.isNotEmpty &&
        (_selectedCategoryId == null || !_availableCategoryIds.contains(_selectedCategoryId))) {
      AppSnack.error(context, 'Please select a valid category');
      return;
    }

    setState(() => _isSaving = true);

    try {
      // Upload first: on failure nothing is written to Firestore.
      final CloudinaryUploadResult? upload =
          await _uploadPickedImage(businessId);

      final selectedCategoryIndex = _selectedCategoryId == null
          ? -1
          : _availableCategoryIds.indexOf(_selectedCategoryId!);

      final product = Product(
        id: '',
        name: _nameController.text.trim(),
        sku: _skuController.text.trim(),
        barcode: _barcodeController.text.trim().isNotEmpty ? _barcodeController.text.trim() : null,
        categoryId: _selectedCategoryId,
        categoryName: selectedCategoryIndex >= 0 ? _availableCategoryNames[selectedCategoryIndex] : null,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        unit: ProductUnits.packet,
        purchasePrice: double.parse(_purchasePriceController.text.trim()),
        sellingPrice: double.parse(_sellingPriceController.text.trim()),
        stockQuantity: _initialStockQuantity,
        lowStockThreshold: _lowStockThreshold,
        imageUrl: upload?.secureUrl,
        imagePublicId: upload?.publicId,
        imageFormat: upload?.format,
        imageWidth: upload?.width,
        imageHeight: upload?.height,
        imageResourceType: upload?.resourceType,
        isActive: _isActive,
        isPublic: _isPublic,
        nameTokens: buildNameTokens(_nameController.text.trim()),
      );

      // Persist product and Cloudinary metadata under the active business.
      // createdBy must be the real signed-in uid (rules enforce equality).
      await ref.read(productWriterProvider).createProduct(
            businessId: businessId,
            product: product,
            createdBy: uid,
          );

      // Refresh the product list so the new product appears immediately.
      await ref.read(productListProvider.notifier).refresh();

      if (!mounted) return;

      AppSnack.success(context, 'Product saved successfully');

      widget.onProductAdded?.call();

      Navigator.of(context).maybePop();
    } on CloudinaryException catch (e) {
      logError(e, null, context: 'AddProductPage.uploadImage');
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'AddProductPage.submit');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(error, fallbackMessage: ErrorMessages.saveProduct)
            .userMessage,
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
      child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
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
      decoration: InputDecoration(labelText: label, helperText: helperText, border: const OutlineInputBorder()),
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
              validator: (value) => value?.trim().isEmpty == true ? 'Required' : null,
            ),

            const SizedBox(height: 16),

            _buildTextField(
              label: 'SKU',
              controller: _skuController,
              helperText: 'Required (unique within the business)',
              validator: (value) => value?.trim().isEmpty == true ? 'Required' : null,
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
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_availableCategoryIds.isNotEmpty)
                    Expanded(
                      child: DropdownButtonFormField<String>(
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
                      ),
                    )
                  else
                    Expanded(
                      child: Text(
                        'No categories yet.',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: Colors.grey),
                      ),
                    ),
                  const SizedBox(width: 12),
                  IconButton(
                    tooltip: 'New category',
                    onPressed: _isSaving ? null : _createCategory,
                    icon: const Icon(Icons.add),
                  ),
                ],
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
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                  return Column(children: [purchaseField, const SizedBox(height: 16), sellingField]);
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
              decoration: const InputDecoration(labelText: 'Initial Stock Quantity', border: OutlineInputBorder()),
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
              decoration: const InputDecoration(labelText: 'Low Stock Threshold', border: OutlineInputBorder()),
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
              subtitle: const Text('Make this product available for sale.'),
              value: _isActive,
              onChanged: (value) {
                setState(() => _isActive = value);
              },
            ),

            const SizedBox(height: 8),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show in Public Shop'),
              subtitle: const Text(
                'List this product in the public storefront catalogue.',
              ),
              value: _isPublic,
              onChanged: (value) {
                setState(() => _isPublic = value);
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
            ProductImageField(
              picked: _pickedImage,
              removed: false,
              existingUrl: null,
              enabled: !_isSaving,
              onPicked: (PickedProductImage? picked) {
                setState(() => _pickedImage = picked);
              },
              onRemovedChanged: (_) {},
            ),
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
              Text('Add Product', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                'Create and configure a new product.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),

        OutlinedButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),

        const SizedBox(width: 8),

        FilledButton.icon(
          onPressed: _isSaving ? null : _submit,
          icon: _isSaving
              ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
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
                            onPressed: _isSaving ? null : _submit,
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
