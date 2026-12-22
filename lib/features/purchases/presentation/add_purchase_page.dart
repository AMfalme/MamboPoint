import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/firebase_providers.dart';


import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../features/auth/providers/session_providers.dart';
import '../../../features/products/providers/product_list_provider.dart';
import '../../../features/purchases/data/purchase_models.dart';
import '../../../features/purchases/data/purchase_repository.dart';
import '../../../features/purchases/providers/purchase_providers.dart';
import '../../../models/product.dart';

class AddPurchasePage extends ConsumerStatefulWidget {
  const AddPurchasePage({super.key});

  @override
  ConsumerState<AddPurchasePage> createState() => _AddPurchasePageState();
}

class _AddPurchasePageState extends ConsumerState<AddPurchasePage> {
  final TextEditingController _qtyCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();

  String? _newProductId;
  bool _isSaving = false;

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  bool _canAddProduct(AddPurchaseState state) {
    if (_newProductId == null) return false;

    final quantity = int.tryParse(_qtyCtrl.text);
    final price = double.tryParse(_priceCtrl.text);

    if (quantity == null || quantity < 1) return false;
    if (price == null || !price.isFinite || price < 0) return false;

    return !state.products.any(
      (line) => line.product.id == _newProductId,
    );
  }

  void _addProduct(
    AddPurchaseState state,
    List<Product> availableProducts,
  ) {
    if (!_canAddProduct(state)) return;

    final matchingProducts = availableProducts.where(
      (product) => product.id == _newProductId,
    );

    if (matchingProducts.isEmpty) {
      AppSnack.error(context, 'Selected product is no longer available.');
      return;
    }

    final product = matchingProducts.first;
    final quantity = int.parse(_qtyCtrl.text);
    final price = double.parse(_priceCtrl.text);

    ref.read(addPurchaseProvider.notifier).addProduct(
          product,
          quantity,
          price,
        );

    _qtyCtrl.clear();
    _priceCtrl.clear();

    setState(() {
      _newProductId = null;
    });
  }
Future<void> _save() async {
  if (_isSaving) return;

  final notifier = ref.read(addPurchaseProvider.notifier);
  final state = ref.read(addPurchaseProvider);

  if (!notifier.isValid) {
    AppSnack.error(
      context,
      'Add at least one valid product before saving.',
    );
    return;
  }

  final userId = ref.read(currentUserIdProvider);

  if (userId == null || userId.isEmpty) {
    AppSnack.error(context, ErrorMessages.sessionExpired);
    return;
  }

  setState(() => _isSaving = true);

  try {
    final businessId = ref.read(requireBusinessIdProvider);

    final purchase = Purchase(
      id: '',
      businessId: businessId,
      supplierName: state.supplier?.toString() ?? '',
      supplierContact: null,
      date: state.date,
      items: state.products.map((line) => line.toLineItem()).toList(),
      subtotal: notifier.subtotal,
      grandTotal: notifier.grandTotal,
      status: 'draft',
      currency: 'KES',
    );

    debugPrint('FIRESTORE INSTANCE: ${ref.read(firestoreProvider)}');
    debugPrint('PURCHASE REPOSITORY: ${ref.read(purchaseRepositoryProvider)}');

    await ref.read(purchaseRepositoryProvider).saveDraft(purchase);

    if (!mounted) return;

    AppSnack.success(context, 'Purchase saved successfully.');

    notifier.reset();
    Navigator.of(context).maybePop();
  } catch (error, stackTrace) {
    logError(
      error,
      stackTrace,
      context: 'AddPurchasePage.save',
    );

    debugPrint('PURCHASE SAVE ERROR: $error');
    debugPrint('PURCHASE SAVE STACK TRACE: $stackTrace');

    if (!mounted) return;

    AppSnack.error(
      context,
      'Purchase save failed: $error',
    );
  } finally {
    if (mounted) {
      setState(() => _isSaving = false);
    }
  }
}
  Widget _header(BuildContext context, ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add Purchase',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Record a purchase from a supplier',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: _isSaving
              ? null
              : () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: _isSaving ? null : _save,
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_isSaving ? 'Saving...' : 'Save Purchase'),
        ),
      ],
    );
  }

  Widget _supplierSection(AddPurchaseState state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Supplier',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Consumer(
              builder: (context, ref, child) {
                final suppliersAsync = ref.watch(suppliersProvider);

                return suppliersAsync.when(
                  data: (suppliers) {
                    if (suppliers.isEmpty) {
                      return const InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Supplier',
                          border: OutlineInputBorder(),
                        ),
                        child: Text('No suppliers available (optional)'),
                      );
                    }

                    return DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Supplier',
                        border: OutlineInputBorder(),
                      ),
                      initialValue: state.supplier as String?,
                      items: suppliers.map<DropdownMenuItem<String>>((supplier) {
                        return DropdownMenuItem<String>(
                          value: supplier.id,
                          child: Text(supplier.name),
                        );
                      }).toList(),
                      onChanged: _isSaving
                          ? null
                          : (value) {
                              ref
                                  .read(addPurchaseProvider.notifier)
                                  .setSupplier(value);
                            },
                    );
                  },
                  loading: () => const InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Supplier',
                      border: OutlineInputBorder(),
                    ),
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, stackTrace) => InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Supplier',
                      border: OutlineInputBorder(),
                    ),
                    child: Text('Error loading suppliers'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateSection(AddPurchaseState state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Purchase Date',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(DateFormat.yMd().format(state.date)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _isSaving
                  ? null
                  : () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: state.date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(
                          const Duration(days: 365),
                        ),
                      );

                      if (picked != null && mounted) {
                        ref
                            .read(addPurchaseProvider.notifier)
                            .setDate(picked);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _productsSection(
    AddPurchaseState state,
    List<Product> products,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Products',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                      labelText: 'Product',
                      border: OutlineInputBorder(),
                      hintText: 'Select product',
                    ),
                    initialValue: _newProductId,
                    items: products.map<DropdownMenuItem<String>>((product) {
                      return DropdownMenuItem<String>(
                        value: product.id,
                        child: Text(
                          product.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: _isSaving
                        ? null
                        : (value) {
                            setState(() => _newProductId = value);
                          },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _qtyCtrl,
                    enabled: !_isSaving,
                    decoration: const InputDecoration(
                      labelText: 'Qty',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _priceCtrl,
                    enabled: !_isSaving,
                    decoration: const InputDecoration(
                      labelText: 'Buying Price',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: !_isSaving && _canAddProduct(state)
                      ? () => _addProduct(state, products)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                  tooltip: 'Add product',
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.products.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No products added yet.'),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: state.products.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final line = state.products[index];

                  return Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(line.product.name),
                      ),
                      Expanded(
                        child: Text('Qty: ${line.quantity}'),
                      ),
                      Expanded(
                        child: Text(
                          'Price: ${line.buyingPrice.toStringAsFixed(2)}',
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Subtotal: ${line.subtotal.toStringAsFixed(2)}',
                        ),
                      ),
                      IconButton(
                        onPressed: _isSaving
                            ? null
                            : () {
                                ref
                                    .read(addPurchaseProvider.notifier)
                                    .removeProduct(line.product.id);
                              },
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Remove',
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _totalsSection() {
    final notifier = ref.watch(addPurchaseProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Totals',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Subtotal:'),
                Text(notifier.subtotal.toStringAsFixed(2)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Grand Total:',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  notifier.grandTotal.toStringAsFixed(2),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(addPurchaseProvider);
    final products = ref.watch(visibleProductsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Purchase'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save'),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, Theme.of(context)),
            const SizedBox(height: 24),
            _supplierSection(state),
            const SizedBox(height: 24),
            _dateSection(state),
            const SizedBox(height: 24),
            _productsSection(state, products),
            const SizedBox(height: 24),
            _totalsSection(),
            const SizedBox(height: 32),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save Purchase as Draft'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
