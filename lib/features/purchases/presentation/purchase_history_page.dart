import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/empty_state.dart';
import '../data/purchase_models.dart';
import 'add_purchase_page.dart';

class PurchaseHistoryPage extends ConsumerStatefulWidget {
  const PurchaseHistoryPage({super.key});

  @override
  ConsumerState<PurchaseHistoryPage> createState() =>
      _PurchaseHistoryPageState();
}

class _PurchaseHistoryPageState
    extends ConsumerState<PurchaseHistoryPage> {
  String _statusFilter = 'all';

  void _openCreatePurchase() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AddPurchasePage(),
      ),
    );
  }

  void _selectStatus(String status) {
    setState(() {
      _statusFilter = status;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchases'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _openCreatePurchase,
              icon: const Icon(Icons.add),
              label: const Text('New Purchase'),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                _buildFilterChip('All', 'all'),
                _buildFilterChip('Draft', 'draft'),
                _buildFilterChip('Received', 'received'),
              ],
            ),
          ),
          Expanded(
            child: _buildEmptyState(),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    return FilterChip(
      label: Text(label),
      selected: _statusFilter == value,
      onSelected: (_) => _selectStatus(value),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: EmptyState(
        icon: Icons.shopping_cart_outlined,
        title: 'No purchases available',
        message:
            'Purchase history will appear here once purchase records '
            'are saved. Create your first purchase to get started.',
        actionLabel: 'Create Purchase',
        onAction: _openCreatePurchase,
      ),
    );
  }
}

/// Purchase details presentation.
///
/// This widget can display a purchase when persistent purchase
/// retrieval is implemented.
class PurchaseDetailsPage extends StatelessWidget {
  const PurchaseDetailsPage({
    super.key,
    required this.purchase,
  });

  final Purchase purchase;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchase Details'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Purchase #${purchase.id}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text('Supplier: ${purchase.supplierName}'),
                  Text('Date: ${purchase.formattedDate}'),
                  Text('Status: ${purchase.status.toUpperCase()}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Purchase Items',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          ...purchase.items.map(
            (item) => Card(
              child: ListTile(
                title: Text(item.productName),
                subtitle: Text(
                  '${item.quantity} ${item.unit} × '
                  'KES ${item.buyingPrice.toStringAsFixed(2)}',
                ),
                trailing: Text(
                  'KES ${item.subtotal.toStringAsFixed(2)}',
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  _totalRow('Subtotal', purchase.subtotal),
                  const Divider(),
                  _totalRow('Grand Total', purchase.grandTotal),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, double amount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          'KES ${amount.toStringAsFixed(2)}',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}