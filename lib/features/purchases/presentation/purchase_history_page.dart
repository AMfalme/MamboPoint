import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/empty_state.dart';
import '../data/purchase_models.dart';
import '../data/purchase_repository.dart';
import '../providers/purchase_providers.dart';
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
    final purchasesAsync = ref.watch(purchaseHistoryProvider);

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
            child: purchasesAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(),
              ),
              error: (error, stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 40,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const Text(
                        'Unable to load purchase history.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        error.toString(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      OutlinedButton.icon(
                        onPressed: () {
                          ref.invalidate(purchaseHistoryProvider);
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (purchases) {
                final filteredPurchases = purchases.where((purchase) {
                  return _statusFilter == 'all' ||
                      purchase.status == _statusFilter;
                }).toList();

                if (filteredPurchases.isEmpty) {
                  return _buildEmptyState();
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(purchaseHistoryProvider);
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: filteredPurchases.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      return _buildPurchaseCard(
                        filteredPurchases[index],
                      );
                    },
                  ),
                );
              },
            ),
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
    final message = _statusFilter == 'all'
        ? 'Purchase history will appear here once purchase records are saved.'
        : 'There are no $_statusFilter purchases yet.';

    return Center(
      child: EmptyState(
        icon: Icons.shopping_cart_outlined,
        title: 'No purchases available',
        message: message,
        actionLabel: 'Create Purchase',
        onAction: _openCreatePurchase,
      ),
    );
  }

  Widget _buildPurchaseCard(Purchase purchase) {
    final theme = Theme.of(context);
    final isReceived = purchase.status == 'received';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PurchaseDetailsPage(
                purchase: purchase,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Purchase #${purchase.id}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _buildStatusBadge(purchase.status),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Supplier: ${purchase.supplierName.isEmpty ? 'Not specified' : purchase.supplierName}',
              ),
              const SizedBox(height: 4),
              Text('Date: ${purchase.formattedDate}'),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${purchase.items.length} item(s)'),
                  Text(
                    'KES ${purchase.grandTotal.toStringAsFixed(2)}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  isReceived ? 'View receipt' : 'View details',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    final isReceived = status == 'received';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: isReceived
            ? Colors.green.withValues(alpha: 0.12)
            : Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: isReceived
              ? Colors.green.shade800
              : Colors.orange.shade800,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Purchase details and receiving
// ---------------------------------------------------------------------------

class PurchaseDetailsPage extends ConsumerStatefulWidget {
  const PurchaseDetailsPage({
    super.key,
    required this.purchase,
  });

  final Purchase purchase;

  @override
  ConsumerState<PurchaseDetailsPage> createState() =>
      _PurchaseDetailsPageState();
}

class _PurchaseDetailsPageState
    extends ConsumerState<PurchaseDetailsPage> {
  bool _isReceiving = false;
  late bool _isReceived;

  @override
  void initState() {
    super.initState();
    _isReceived = widget.purchase.status == 'received';
  }

  Future<void> _confirmReceivePurchase() async {
    if (_isReceived || _isReceiving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Receive Purchase?'),
          content: Text(
            'You are about to receive purchase #${widget.purchase.id}.\n\n'
            'This will increase the stock quantities of all '
            '${widget.purchase.items.length} purchased item(s) '
            'and record the inventory movements.\n\n'
            'This action cannot be reversed from the purchase history.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('Confirm Receipt'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    await _receivePurchase();
  }

  Future<void> _receivePurchase() async {
    final user = ref.read(firebaseAuthProvider).currentUser;

    if (user == null) {
      _showMessage(
        'Your session has expired. Please sign in again.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isReceiving = true;
    });

    try {
      await ref.read(purchaseRepositoryProvider).receivePurchase(
            businessId: widget.purchase.businessId,
            purchaseId: widget.purchase.id,
            receivedBy: user.uid,
          );

      if (!mounted) return;

      setState(() {
        _isReceived = true;
        _isReceiving = false;
      });

      ref.invalidate(purchaseHistoryProvider);

      _showMessage(
        'Purchase received successfully. Inventory has been updated.',
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isReceiving = false;
      });

      _showMessage(
        _getReceiveErrorMessage(error),
        isError: true,
      );
    }
  }

  String _getReceiveErrorMessage(Object error) {
    if (error is StateError) {
      return error.message.toString();
    }

    if (error is FirebaseException) {
      if (error.code == 'permission-denied') {
        return 'You do not have permission to receive this purchase.';
      }

      if (error.code == 'unavailable') {
        return 'Unable to connect to the server. Please try again.';
      }

      if (error.code == 'not-found') {
        return 'The purchase or one of its products could not be found.';
      }

      return error.message ?? 'Unable to receive this purchase.';
    }

    return 'Failed to receive purchase. Please try again.';
  }

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Colors.red.shade700 : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final purchase = widget.purchase;
    final theme = Theme.of(context);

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
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _infoRow(
                    'Supplier',
                    purchase.supplierName.isEmpty
                        ? 'Not specified'
                        : purchase.supplierName,
                  ),
                  _infoRow('Date', purchase.formattedDate),
                  _infoRow(
                    'Status',
                    _isReceived ? 'RECEIVED' : 'DRAFT',
                  ),
                  if (_isReceived) ...[
                    const Divider(height: AppSpacing.lg),
                    const Row(
                      children: [
                        Icon(
                          Icons.check_circle,
                          color: Colors.green,
                        ),
                        SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'This purchase has been received.',
                            style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (purchase.receivedBy != null)
                      _infoRow(
                        'Received by',
                        purchase.receivedBy!,
                      ),
                    if (purchase.receivedAt != null)
                      _infoRow(
                        'Received on',
                        _formatDateTime(purchase.receivedAt!),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Purchase Items (${purchase.items.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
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
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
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
          const SizedBox(height: AppSpacing.lg),

          // Draft purchases can be received.
          // Received purchases cannot be received a second time.
          if (!_isReceived)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isReceiving
                    ? null
                    : _confirmReceivePurchase,
                icon: _isReceiving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.inventory_2_outlined),
                label: Text(
                  _isReceiving
                      ? 'Receiving Purchase...'
                      : 'Mark as Received',
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                  ),
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.check_circle,
                    color: Colors.green,
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Text(
                    'Purchase Received',
                    style: TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.grey,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();

    final date = local.toString().substring(0, 10);
    final time = local.toString().substring(11, 16);

    return '$date at $time';
  }

  Widget _totalRow(String label, double amount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          'KES ${amount.toStringAsFixed(2)}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}