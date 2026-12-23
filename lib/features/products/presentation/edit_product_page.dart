
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/cloudinary_config.dart';
import '../../../core/layout/app_shell.dart';
import '../../../core/navigation/app_destination.dart';
import '../../../core/providers/cloudinary_provider.dart';
import '../../../core/services/cloudinary_service.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/utils/search_tokens.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../models/category.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';
import 'widgets/create_category_dialog.dart';
import 'widgets/product_image_field.dart';

/// Screen for editing an existing product.
///
/// Uses the shared AppShell for global application navigation,
/// branding, sidebar and top navigation.
class EditProductPage extends ConsumerStatefulWidget {
  const EditProductPage({
    required this.product,
    required this.onProductUpdated,
    this.onSelectDestination,
    super.key,
  });

  final Product product;
  final VoidCallback onProductUpdated;
  final ValueChanged<AppDestination>? onSelectDestination;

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
  List<String> _availableCategoryIds = [];
  List<String> _availableCategoryNames = [];

  bool _isActive = true;
  bool _isPublic = false;
  bool _isSaving = false;
  bool _isLoadingCategories = true;

  /// Newly picked image (uploaded at save time), or null.
  PickedProductImage? _pickedImage;

  /// Whether the existing Cloudinary image was removed in this edit.
  bool _imageRemoved = false;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
    _loadCategories();
  }

  void _initializeControllers() {
    final product = widget.product;

    _nameController = TextEditingController(text: product.name);

    _descriptionController = TextEditingController(
      text: product.description ?? '',
    );

    _skuController = TextEditingController(text: product.sku);

    _barcodeController = TextEditingController(
      text: product.barcode ?? '',
    );

    _purchasePriceController = TextEditingController(
      text: product.purchasePrice.toStringAsFixed(2),
    );

    _sellingPriceController = TextEditingController(
      text: product.sellingPrice.toStringAsFixed(2),
    );

    _selectedCategoryId = product.categoryId;

    _availableCategoryIds = product.categoryId != null
        ? [product.categoryId!]
        : [];

    _isActive = product.isActive;
    _isPublic = product.isPublic;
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

  // ---------------------------------------------------------------------------
  // CATEGORY MANAGEMENT
  // ---------------------------------------------------------------------------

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
      logError(error, stackTrace, context: 'EditProductPage.createCategory');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(error, fallbackMessage: ErrorMessages.saveCategory)
            .userMessage,
      );
    }
  }

  Future<void> _loadCategories({String? selectId}) async {
    try {
      final String businessId = ref.read(requireBusinessIdProvider);

      final List<Category> categories = await ref
          .read(categoryRepositoryProvider)
          .fetchCategories(
            businessId: businessId,
            includeInactive: false,
          );

      if (!mounted) return;

      setState(() {
        _availableCategoryIds =
            categories.map((Category c) => c.id).toList(growable: false);
        _availableCategoryNames =
            categories.map((Category c) => c.name).toList(growable: false);

        if (selectId != null && categories.any((c) => c.id == selectId)) {
          _selectedCategoryId = selectId;
        } else if (!_availableCategoryIds.contains(_selectedCategoryId)) {
          _selectedCategoryId = _availableCategoryIds.isNotEmpty
              ? _availableCategoryIds.first
              : null;
        }
        _isLoadingCategories = false;
      });
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'EditProductPage.loadCategories');
      if (!mounted) return;
      setState(() => _isLoadingCategories = false);
      AppSnack.error(
        context,
        mapError(error, fallbackMessage: ErrorMessages.loadCategories)
            .userMessage,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // FORM VALIDATION
  // ---------------------------------------------------------------------------

  bool _validateAndSave() {
    if (!_formKey.currentState!.validate()) {
      return false;
    }

    if (_selectedCategoryId == null) {
      AppSnack.error(context, 'Please select a product category');
      return false;
    }

    return true;
  }

  // ---------------------------------------------------------------------------
  // PRODUCT IMAGE
  // ---------------------------------------------------------------------------

  /// Uploads a newly picked image at save time. Returns null when the
  /// user kept the existing image; throws on failure so nothing is
  /// written to Firestore.
  Future<CloudinaryUploadResult?> _uploadPickedImage(String businessId) async {
    final PickedProductImage? picked = _pickedImage;
    if (picked == null) return null;

    return ref.read(cloudinaryServiceProvider).uploadImage(
          bytes: picked.bytes,
          fileName: picked.fileName,
          folder: CloudinaryConfig.productFolder(businessId: businessId),
        );
  }

  // ---------------------------------------------------------------------------
  // SAVE PRODUCT
  // ---------------------------------------------------------------------------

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

    setState(() => _isSaving = true);

    try {
      // Upload first: on failure the stored product is untouched.
      final CloudinaryUploadResult? upload =
          await _uploadPickedImage(businessId);

      final int categoryIndex = _selectedCategoryId == null
          ? -1
          : _availableCategoryIds.indexOf(_selectedCategoryId!);
      final String? categoryName = categoryIndex >= 0
          ? _availableCategoryNames[categoryIndex]
          : widget.product.categoryName;

      final Product original = widget.product;

      // copyWith cannot clear nullable fields, so build explicitly:
      // picked -> new Cloudinary metadata; removed -> all image fields
      // null; otherwise keep the existing image untouched.
      final Product updatedProduct = Product(
        id: original.id,
        businessId: businessId,
        ownerId: original.ownerId,
        name: _nameController.text.trim(),
        sku: _skuController.text.trim(),
        barcode: _barcodeController.text.trim().isNotEmpty
            ? _barcodeController.text.trim()
            : null,
        categoryId: _selectedCategoryId,
        categoryName: categoryName,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        unit: original.unit,
        purchasePrice: double.parse(_purchasePriceController.text.trim()),
        sellingPrice: double.parse(_sellingPriceController.text.trim()),
        stockQuantity: original.stockQuantity,
        lowStockThreshold: original.lowStockThreshold,
        imageUrl: upload != null
            ? upload.secureUrl
            : (_imageRemoved ? null : original.imageUrl),
        imagePublicId: upload != null
            ? upload.publicId
            : (_imageRemoved ? null : original.imagePublicId),
        imageFormat: upload != null
            ? upload.format
            : (_imageRemoved ? null : original.imageFormat),
        imageWidth: upload != null
            ? upload.width
            : (_imageRemoved ? null : original.imageWidth),
        imageHeight: upload != null
            ? upload.height
            : (_imageRemoved ? null : original.imageHeight),
        imageResourceType: upload != null
            ? upload.resourceType
            : (_imageRemoved ? null : original.imageResourceType),
        isActive: _isActive,
        isPublic: _isPublic,
        createdAt: original.createdAt,
        updatedAt: original.updatedAt,
        createdBy: original.createdBy,
        updatedBy: original.updatedBy,
        nameTokens: buildNameTokens(_nameController.text.trim()),
      );

      await ref.read(productWriterProvider).updateProduct(
            businessId: businessId,
            product: updatedProduct,
            updatedBy: uid,
          );

      if (!mounted) return;

      await ref.read(productListProvider.notifier).refresh();
      widget.onProductUpdated();

      if (!mounted) return;
      AppSnack.success(context, 'Product updated successfully');
      Navigator.of(context).maybePop();
    } on CloudinaryException catch (e) {
      logError(e, null, context: 'EditProductPage.uploadImage');
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'EditProductPage.submit');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(error, fallbackMessage: ErrorMessages.saveProduct)
            .userMessage,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ---------------------------------------------------------------------------
  // PAGE HEADER
  // ---------------------------------------------------------------------------

  Widget _buildPageHeader(bool canManage) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Edit Product',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Update product information, pricing and availability.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 12),
        if (canManage)
          FilledButton.icon(
            onPressed: _isSaving ? null : _submit,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Save Changes'),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // FORM SECTIONS
  // ---------------------------------------------------------------------------

  Widget _buildProductInformation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Basic Information',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 20),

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
      ],
    );
  }

  Widget _buildCategorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Category',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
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
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Product Category',
                      border: OutlineInputBorder(),
                    ),
                    items: List<DropdownMenuItem<String>>.generate(
                      _availableCategoryIds.length,
                      (int index) => DropdownMenuItem<String>(
                        value: _availableCategoryIds[index],
                        child: Text(_availableCategoryNames[index]),
                      ),
                    ),
                    onChanged: (newValue) {
                      setState(() => _selectedCategoryId = newValue);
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
          )
      ],
    );
  }

  Widget _buildPricingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pricing',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 550;

            final purchaseField = TextFormField(
              controller: _purchasePriceController,
              decoration: const InputDecoration(
                labelText: 'Purchase Price',
                border: OutlineInputBorder(),
                helperText: 'e.g. 80',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                if (value?.trim().isEmpty == true) {
                  return 'Required';
                }

                if (double.tryParse(value!) == null) {
                  return 'Invalid number';
                }

                if (double.parse(value) < 0) {
                  return 'Cannot be negative';
                }

                return null;
              },
            );

            final sellingField = TextFormField(
              controller: _sellingPriceController,
              decoration: const InputDecoration(
                labelText: 'Selling Price',
                border: OutlineInputBorder(),
                helperText: 'e.g. 120',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                if (value?.trim().isEmpty == true) {
                  return 'Required';
                }

                if (double.tryParse(value!) == null) {
                  return 'Invalid number';
                }

                if (double.parse(value) < 0) {
                  return 'Cannot be negative';
                }

                return null;
              },
            );

            if (!isWide) {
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
    );
  }

  Widget _buildStockSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Stock Information',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 16),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.inventory_2_outlined),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Current Stock Quantity'),
              ),
              Text(
                '${widget.product.stockQuantity}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        Text(
          'Stock adjustments are managed through Stock Management.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildImageSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Product Image',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 16),
        ProductImageField(
          picked: _pickedImage,
          removed: _imageRemoved,
          existingUrl: widget.product.imageUrl,
          enabled: !_isSaving,
          onPicked: (PickedProductImage? picked) {
            setState(() => _pickedImage = picked);
          },
          onRemovedChanged: (bool removed) {
            setState(() => _imageRemoved = removed);
          },
        ),
      ],
    );
  }

  Widget _buildAvailabilitySection() {
    return Column(
      children: <Widget>[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Product Availability'),
          subtitle: Text(
            _isActive
                ? 'This product is active and available.'
                : 'This product is inactive.',
          ),
          value: _isActive,
          onChanged: (value) {
            setState(() => _isActive = value);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show in Public Shop'),
          subtitle: Text(
            _isPublic
                ? 'Listed in the public storefront catalogue.'
                : 'Not listed in the public storefront.',
          ),
          value: _isPublic,
          onChanged: (value) {
            setState(() => _isPublic = value);
          },
        ),
      ],
    );
  }

  Widget _buildSectionCard({
    required Widget child,
  }) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PAGE CONTENT
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(canManageProductsProvider);

    return AppShell(
      currentDestination: AppDestination.products,
      onDestinationSelected: widget.onSelectDestination,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPageHeader(canManage),

                const SizedBox(height: 24),

                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSectionCard(
                        child: _buildProductInformation(),
                      ),

                      const SizedBox(height: 20),

                      _buildSectionCard(
                        child: _buildCategorySection(),
                      ),

                      const SizedBox(height: 20),

                      _buildSectionCard(
                        child: _buildPricingSection(),
                      ),

                      const SizedBox(height: 20),

                      _buildSectionCard(
                        child: _buildStockSection(),
                      ),

                      const SizedBox(height: 20),

                      _buildSectionCard(
                        child: _buildImageSection(),
                      ),

                      const SizedBox(height: 20),

                      _buildSectionCard(
                        child: _buildAvailabilitySection(),
                      ),

                      const SizedBox(height: 24),

                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          spacing: 12,
                          children: [
                            OutlinedButton(
                              onPressed: () =>
                                  Navigator.of(context).maybePop(),
                              child: const Text('Cancel'),
                            ),
                            if (canManage)
                              FilledButton.icon(
                                onPressed: _isSaving ? null : _submit,
                                icon: const Icon(Icons.save_outlined),
                                label: const Text('Save Changes'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
