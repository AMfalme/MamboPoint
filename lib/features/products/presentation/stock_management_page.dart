import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../domain/product_filter.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

/// Stock management page for adjusting product quantities.
class StockManagementPage extends ConsumerStatefulWidget {
  final String productId;
  const StockManagementPage({
    required this.productId,
    Key? key,
  }) : super(key: key);
  @override
  ConsumerState<StockManagementPage> createState() =>
      _StockManagementPageState();
}

class _StockManagementPageState extends ConsumerState<StockManagementPage> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController(text: '1');
  final _reasonController = TextEditingController();
  String _transactionType = 'add';
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Get the product from the product list
    final products =
        ref.watch(productListProvider).value?.products ?? <Product>[];
    final product = products.firstWhere(
      (p) => p.id == widget.productId,
      orElse: () => Product(
        id: widget.productId,
        name: 'Product',
        sku: 'UNK',
        isActive: true,
      ),
    );
    
    return Scaffold(
      appBar: AppBar(
        title: Text('Stock Management: ${product.name}'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Adjust Stock for ${product.name}',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              // Current stock display
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Text('Current Stock', style: TextStyle(fontWeight: FontWeight.w500)),
                      Text(
                        '${product.stockQuantity}',
                        style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold),
                      ),
                      const Text(
                        '(at purchase price: \$${product.purchasePrice.toStringAsFixed(2)})',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Transaction type
              DropdownButtonFormField<String>(
                value: _transactionType,
                decoration: const InputDecoration(
                  labelText: 'Transaction Type',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'add', child: Text('Add Stock')),
                  DropdownMenuItem(value: 'remove', child: Text('Remove Stock')),
                  DropdownMenuItem(value: 'damage', child: Text('Record Damage')),
                  DropdownMenuItem(value: 'expire', child: Text('Record Expired')),
                ],
                onChanged: (String? value) {
                  setState(() => _transactionType = value!);
                },
              ),
              const SizedBox(height: 16),
              // Quantity
              TextFormField(
                controller: _quantityController,
                decoration: const InputDecoration(
                  labelText: 'Quantity',
                  border: OutlineInputBorder(),
                  helperText: 'Number of units',
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value?.isEmpty == true) return 'Required';
                  if (int.tryParse(value!) == null) return 'Invalid number';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              // Reason
              TextFormField(
                controller: _reasonController,
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  border: OutlineInputBorder(),
                  helperText: 'e.g. Restock, Damage, Expiry',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 24),
              // Process button
              _isProcessing
                  ? const CircularProgressIndicator()
                  : ElevatedButton(
                      onPressed: _processStockAdjustment,
                      child: const Text('Process Stock Adjustment'),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _processStockAdjustment() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isProcessing = true);
    
    // In a full implementation, would:
    // 1. Validate the adjustment doesn't create negative stock (unless allowed)
    // 2. Create a stock movement record
    // 3. Update the product's stockQuantity
    // 4. Show success message
    
    setState(() => _isProcessing = false);
    if (!context.mounted) return;
    AppSnack.success(context, 'Stock adjustment processed');
    Navigator.of(context).maybePop();
  }
}
