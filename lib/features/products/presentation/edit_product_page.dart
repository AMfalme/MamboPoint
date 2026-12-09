
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/app_shell.dart';
import '../../../core/navigation/app_destination.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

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

  bool _isActive = true;
  bool _isImageUpdating = false;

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

  Future<void> _loadCategories() async {
    final businessId = ref.read(requireBusinessIdProvider);

    if (businessId == null || businessId.isEmpty) return;

    final categories = await ref
        .read(categoryRepositoryProvider)
        .fetchCategories(
          businessId: businessId,
          includeInactive: false,
        );

    if (!mounted) return;

    final categoryIds = categories.map((category) => category.id).toList();

    setState(() {
      _availableCategoryIds = categoryIds;

      if (!_availableCategoryIds.contains(_selectedCategoryId)) {
        _selectedCategoryId = _availableCategoryIds.isNotEmpty
            ? _availableCategoryIds.first
            : null;
      }
    });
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

  Future<void> _pickAndUploadImage() async {
    setState(() => _isImageUpdating = true);

    // Image replacement is not yet implemented.
    // Existing Cloudinary image metadata remains unchanged.

    if (!mounted) return;

    setState(() => _isImageUpdating = false);

    AppSnack.info(
      context,
      'Image replacement is not yet implemented.',
    );
  }

  // ---------------------------------------------------------------------------
  // SAVE PRODUCT
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    if (!_validateAndSave()) return;

    final businessId = ref.read(requireBusinessIdProvider);

    if (businessId == null || businessId.isEmpty) {
      AppSnack.error(context, 'Please sign in to manage products');
      return;
    }

    if (!ref.read(canManageProductsProvider)) {
      AppSnack.error(context, 'You do not have permission to edit products');
      return;
    }

    final updatedProduct = widget.product.copyWith(
      name: _nameController.text.trim(),
      sku: _skuController.text.trim(),
      barcode: _barcodeController.text.trim().isNotEmpty
          ? _barcodeController.text.trim()
          : null,
      categoryId: _selectedCategoryId,
      description: _descriptionController.text.trim(),
      purchasePrice: double.parse(_purchasePriceController.text),
      sellingPrice: double.parse(_sellingPriceController.text),
      isActive: _isActive,
      imageUrl: widget.product.imageUrl,
      imagePublicId: widget.product.imagePublicId,
      imageFormat: widget.product.imageFormat,
      imageWidth: widget.product.imageWidth,
      imageHeight: widget.product.imageHeight,
      imageResourceType: widget.product.imageResourceType,
    );

    // TODO: Persist updatedProduct using the product repository's
    // update method. The original implementation did not perform
    // a database update here.

    ref.read(productListProvider.notifier).refresh();

    widget.onProductUpdated();

    if (mounted) {
      Navigator.of(context).maybePop();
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
            onPressed: _isImageUpdating ? null : _submit,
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

        if (_availableCategoryIds.isNotEmpty)
          DropdownButtonFormField<String>(
            value: _selectedCategoryId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Product Category',
              border: OutlineInputBorder(),
            ),
            items: _availableCategoryIds.map((id) {
              return DropdownMenuItem<String>(
                value: id,
                child: Text(id),
              );
            }).toList(),
            onChanged: (newValue) {
              setState(() => _selectedCategoryId = newValue);
            },
            validator: (value) =>
                value == null ? 'Please select a category' : null,
          )
        else
          const Text(
            'No categories available. Create a category first.',
          ),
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

        if (_isImageUpdating)
          const SkeletonBox(
            width: double.infinity,
            height: 180,
          )
        else if (widget.product.imageUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              widget.product.imageUrl!,
              width: double.infinity,
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return const SizedBox(
                  height: 180,
                  child: Center(
                    child: Icon(Icons.broken_image_outlined, size: 40),
                  ),
                );
              },
            ),
          )
        else
          Container(
            width: double.infinity,
            height: 180,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.image_outlined, size: 40),
                  SizedBox(height: 8),
                  Text('No product image'),
                ],
              ),
            ),
          ),

        const SizedBox(height: 12),

        OutlinedButton.icon(
          onPressed: _isImageUpdating ? null : _pickAndUploadImage,
          icon: const Icon(Icons.upload_outlined),
          label: const Text('Replace Product Image'),
        ),
      ],
    );
  }

  Widget _buildAvailabilitySection() {
    return SwitchListTile(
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
                                onPressed: _isImageUpdating ? null : _submit,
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
