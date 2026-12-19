import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/layout/app_shell.dart';
import '../../../core/navigation/app_destination.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../features/auth/providers/session_providers.dart';
import '../../../features/products/providers/product_list_provider.dart';
import '../../../models/product.dart';
import '../../../features/purchases/providers/purchase_providers.dart';
import '../../../core/widgets/app_snack.dart';

class AddPurchasePage extends ConsumerStatefulWidget {
  const AddPurchasePage({super.key, this.onPurchaseAdded});
  final VoidCallback? onPurchaseAdded;

  @override
  ConsumerState<AddPurchasePage> createState() => _AddPurchasePageState();
}

class _AddPurchasePageState extends ConsumerState<AddPurchasePage> {
  late final AddPurchaseNotifier _n;

  // Controllers for the "add product" row
  final TextEditingController _qtyCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();
  String? _newProductId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _n.reset());
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _n.reset();
    super.dispose();
  }

  bool _canAddProduct(AddPurchaseState state) {
    if (_newProductId == null) return false;
    final qty = int.tryParse(_qtyCtrl.text) ?? 0;
    final price = double.tryParse(_priceCtrl.text) ?? -1;
    if (qty < 1) return false;
    if (price < 0) return false;
    // Prevent duplicate product lines
    if (state.products.any((l) => l.product.id == _newProductId)) return false;
    return true;
  }

  void _addProduct(AddPurchaseState state) {
    if (!_canAddProduct(state)) return;
    final product = state.products
        .map((l) => l.product)
        .firstWhere(
          (p) => p.id == _newProductId,
          orElse: () {
            // Should not happen because we validated, but fallback to visible products
            final all = ref.read(visibleProductsProvider);
            return all.firstWhere((p) => p.id == _newProductId);
          },
        );
    final qty = int.parse(_qtyCtrl.text);
    final price = double.parse(_priceCtrl.text);
    _n.addProduct(product, qty, price);
    _qtyCtrl.clear();
    _priceCtrl.clear();
    setState(() => _newProductId = null);
  }

  Future<void> _save() async {
    final notifier = ref.read(addPurchaseProvider.notifier);
    if (!notifier.isValid) return;
    final uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    if (!ref.read(canManageProductsProvider)) {
      AppSnack.error(context, ErrorMessages.noPermission);
      return;
    }
    try {
      AppSnack.success(context, 'Purchase saved as draft');
      widget.onPurchaseAdded?.call();
      if (mounted) Navigator.of(context).maybePop();
    } catch (e, st) {
      logError(e, st, context: 'AddPurchasePage.submit');
      if (!mounted) return;
      AppSnack.error(context, 'Failed to save purchase');
    }
  }

  Widget _header(BuildContext context, ThemeData theme) {
    final notifier = ref.read(addPurchaseProvider.notifier);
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
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: notifier.isValid ? _save : null,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Save Purchase'),
        ),
      ],
    );
  }

  Widget _supplierSection(AddPurchaseState state) {
    return Consumer(
      builder: (context, ref, child) {
        final suppliers = ref.watch(suppliersProvider);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Supplier',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    labelText: 'Supplier',
                    border: OutlineInputBorder(),
                  ),
                  value: state.supplier as String?,
                  items: suppliers.map<DropdownMenuItem<String>>((x) {
                    final name = x.toString();
                    return DropdownMenuItem<String>(
                      value: name,
                      child: Text(name),
                    );
                  }).toList(),
                  onChanged: (value) => _n.setSupplier(value),
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Please select a supplier'
                      : null,
                ),
              ],
            ),
          ),
        );
      },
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
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(DateFormat.yMd().format(state.date)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: state.date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) _n.setDate(picked);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _prod(AddPurchaseState state, List<Product> products) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Products',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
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
                    value: _newProductId,
                    items: products.map<DropdownMenuItem<String>>((p) {
                      return DropdownMenuItem<String>(
                        value: p.id,
                        child: Text(p.name),
                      );
                    }).toList(),
                    onChanged: (value) => setState(() => _newProductId = value),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _qtyCtrl,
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
                const SizedBox(width: 12),
                IconButton(
                  onPressed: _canAddProduct(state)
                      ? () => _addProduct(state)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                  tooltip: 'Add product',
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.products.isEmpty)
              const Text('No products added yet')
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
                      Expanded(flex: 3, child: Text(line.product.name)),
                      Expanded(child: Text('Qty: ${line.quantity}')),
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
                        onPressed: () => _n.removeProduct(line.product.id),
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

  Widget _pri() {
    final notifier = ref.read(addPurchaseProvider.notifier);
    final subtotal = notifier.subtotal;
    final grandTotal = notifier.grandTotal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Totals',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Subtotal:'),
                Text(subtotal.toStringAsFixed(2)),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Grand Total:'),
                Text(grandTotal.toStringAsFixed(2)),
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
    return AppShell(
      currentDestination: AppDestination.purchases,
      onDestinationSelected: (_) {},
      child: SingleChildScrollView(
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
            _prod(state, products),
            const SizedBox(height: 24),
            _pri(),
            const SizedBox(height: 32),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: ref.read(addPurchaseProvider.notifier).isValid
                    ? _save
                    : null,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save Purchase as Draft'),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
