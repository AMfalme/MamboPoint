import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/product.dart';
import '../../auth/providers/session_providers.dart';
import '../../products/providers/product_list_provider.dart';
import '../data/sale_models.dart';
import '../providers/sale_providers.dart';

/// Adjustment history (live stream of `adjustment` movements) with
/// search/product/type/date refinement, plus the New Adjustment flow.
///
/// The form only previews math from the loaded product snapshot; the
/// repository re-reads live stock inside the transaction and is the
/// authority on validity.
class StockAdjustmentsPage extends ConsumerStatefulWidget {
  const StockAdjustmentsPage({super.key});

  @override
  ConsumerState<StockAdjustmentsPage> createState() =>
      _StockAdjustmentsPageState();
}

class _StockAdjustmentsPageState extends ConsumerState<StockAdjustmentsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  AdjustmentType? _typeFilter;
  DateTimeRange? _dateRange;
  String? _productFilterId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(InventoryMovement movement, Map<String, Product> byId) {
    if (_typeFilter != null && movement.adjustmentType != _typeFilter) {
      return false;
    }
    if (_productFilterId != null && movement.productId != _productFilterId) {
      return false;
    }
    final DateTimeRange? range = _dateRange;
    if (range != null) {
      final DateTime? at = movement.createdAt;
      if (at == null || at.isBefore(range.start) || at.isAfter(range.end)) {
        return false;
      }
    }
    if (_query.isNotEmpty) {
      final Product? product = byId[movement.productId];
      final String haystack = [
        product?.name ?? '',
        product?.sku ?? '',
        movement.id,
        movement.reference ?? '',
        movement.notes ?? '',
        movement.reasonCode?.label ?? '',
      ].join(' ').toLowerCase();
      if (!haystack.contains(_query)) return false;
    }
    return true;
  }

  Future<void> _pickDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _dateRange,
    );
    if (picked != null) setState(() => _dateRange = picked);
  }

  @override
  Widget build(BuildContext context) {
    final String businessId = ref.watch(requireBusinessIdProvider);
    final bool canAdjust = ref.watch(canAdjustStockProvider);
    final AsyncValue<List<InventoryMovement>> history = ref.watch(
      adjustmentHistoryProvider(businessId),
    );
    final List<Product> products =
        ref.watch(productListProvider).value?.products ?? const <Product>[];
    final Map<String, Product> byId = <String, Product>{
      for (final Product p in products) p.id: p,
    };

    return RefreshIndicator(
      onRefresh: () async =>
          ref.invalidate(adjustmentHistoryProvider(businessId)),
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Stock Adjustments',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Manual stock corrections with a full audit trail.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (canAdjust)
                FilledButton.icon(
                  onPressed: () => _showNewAdjustment(products),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New Adjustment'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              hintText: 'Search product, SKU, reference or notes...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (String value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildFilterChips(products),
          const SizedBox(height: AppSpacing.md),
          _buildHistory(businessId, history, byId, products, canAdjust),
        ],
      ),
    );
  }

  Widget _buildFilterChips(List<Product> products) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        DropdownButton<AdjustmentType?>(
          value: _typeFilter,
          hint: const Text('All types'),
          items: const <DropdownMenuItem<AdjustmentType?>>[
            DropdownMenuItem<AdjustmentType?>(
              value: null,
              child: Text('All types'),
            ),
            DropdownMenuItem<AdjustmentType?>(
              value: AdjustmentType.increase,
              child: Text('Increase'),
            ),
            DropdownMenuItem<AdjustmentType?>(
              value: AdjustmentType.decrease,
              child: Text('Decrease'),
            ),
            DropdownMenuItem<AdjustmentType?>(
              value: AdjustmentType.correction,
              child: Text('Correction'),
            ),
          ],
          onChanged: (AdjustmentType? value) =>
              setState(() => _typeFilter = value),
        ),
        DropdownButton<String?>(
          value: _productFilterId,
          hint: const Text('All products'),
          items: <DropdownMenuItem<String?>>[
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All products'),
            ),
            for (final Product p in products)
              DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
          ],
          onChanged: (String? value) =>
              setState(() => _productFilterId = value),
        ),
        OutlinedButton.icon(
          onPressed: _pickDateRange,
          icon: const Icon(Icons.date_range_outlined, size: 16),
          label: Text(
            _dateRange == null
                ? 'Any date'
                : '${_dateRange!.start.year}-${_dateRange!.start.month}-${_dateRange!.start.day} → '
                      '${_dateRange!.end.year}-${_dateRange!.end.month}-${_dateRange!.end.day}',
          ),
        ),
        if (_dateRange != null)
          TextButton(
            onPressed: () => setState(() => _dateRange = null),
            child: const Text('Clear date'),
          ),
      ],
    );
  }

  Widget _buildHistory(
    String businessId,
    AsyncValue<List<InventoryMovement>> history,
    Map<String, Product> byId,
    List<Product> products,
    bool canAdjust,
  ) {
    return history.when(
      loading: () => const Card(child: SkeletonRows(rows: 5)),
      error: (Object error, StackTrace _) => Card(
        child: ErrorState(
          message: mapError(
            error,
            fallbackMessage: 'We could not load stock adjustments.',
          ).userMessage,
          onRetry: () => ref.invalidate(adjustmentHistoryProvider(businessId)),
        ),
      ),
      data: (List<InventoryMovement> movements) {
        final List<InventoryMovement> filtered = movements
            .where((InventoryMovement m) => _matches(m, byId))
            .toList(growable: false);
        if (filtered.isEmpty) {
          return Card(
            child: EmptyState(
              icon: Icons.tune_rounded,
              title: movements.isEmpty ? 'No adjustments yet' : 'No matches',
              message: movements.isEmpty
                  ? 'Manual stock corrections will appear here.'
                  : 'Try different filters.',
              actionLabel: canAdjust && movements.isEmpty
                  ? 'New Adjustment'
                  : null,
              onAction: canAdjust && movements.isEmpty
                  ? () => _showNewAdjustment(products)
                  : null,
              actionIcon: Icons.add,
            ),
          );
        }
        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              for (int i = 0; i < filtered.length; i++) ...<Widget>[
                _AdjustmentRow(
                  movement: filtered[i],
                  product: byId[filtered[i].productId],
                ),
                if (i != filtered.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        );
      },
    );
  }

  /// New Adjustment dialog (preview only; repository recomputes live).
  Future<void> _showNewAdjustment(List<Product> products) async {
    final String? uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    if (products.isEmpty) {
      AppSnack.error(context, 'Add a product before adjusting stock.');
      return;
    }
    final String businessId = ref.read(requireBusinessIdProvider);

    Product selected = products.first;
    AdjustmentType type = AdjustmentType.increase;
    AdjustmentReason reason = AdjustmentReason.openingStock;
    final TextEditingController quantityController = TextEditingController();
    final TextEditingController notesController = TextEditingController();
    final TextEditingController referenceController = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    String? pendingAdjustmentId;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            final int? entered = int.tryParse(quantityController.text.trim());
            final ({int delta, int resulting})? preview = entered == null
                ? null
                : computeAdjustment(
                    previousStock: selected.stockQuantity,
                    type: type,
                    entered: entered,
                  );
            final List<AdjustmentReason> reasons = AdjustmentReason.forType(
              type,
            );
            if (!reasons.contains(reason)) reason = reasons.first;
            return AlertDialog(
              title: const Text('New stock adjustment'),
              content: Form(
                key: formKey,
                child: SizedBox(
                  width: 440,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        DropdownButtonFormField<Product>(
                          isExpanded: true,
                          initialValue: selected,
                          decoration: const InputDecoration(
                            labelText: 'Product',
                            border: OutlineInputBorder(),
                          ),
                          items: products
                              .map(
                                (Product p) => DropdownMenuItem<Product>(
                                  value: p,
                                  child: Text(
                                    '${p.name} (${p.sku}) — ${p.stockQuantity} ${p.unit}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (Product? value) {
                            if (value != null) {
                              setDialogState(() => selected = value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: <Widget>[
                            for (final AdjustmentType t
                                in AdjustmentType.values) ...<Widget>[
                              Expanded(
                                child: ChoiceChip(
                                  label: Text(switch (t) {
                                    AdjustmentType.increase => 'Increase',
                                    AdjustmentType.decrease => 'Decrease',
                                    AdjustmentType.correction => 'Correction',
                                  }),
                                  selected: type == t,
                                  onSelected: (_) =>
                                      setDialogState(() => type = t),
                                ),
                              ),
                              if (t != AdjustmentType.correction)
                                const SizedBox(width: 8),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: quantityController,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: switch (type) {
                              AdjustmentType.increase => 'Quantity to add',
                              AdjustmentType.decrease => 'Quantity to remove',
                              AdjustmentType.correction =>
                                'Counted quantity on hand',
                            },
                            helperText:
                                'Current stock: ${selected.stockQuantity} ${selected.unit}',
                            border: const OutlineInputBorder(),
                          ),
                          validator: (String? value) {
                            final int? parsed = int.tryParse(
                              (value ?? '').trim(),
                            );
                            if (parsed == null) return 'Enter a whole number';
                            if (type == AdjustmentType.correction) {
                              if (parsed < 0) return 'Count cannot be negative';
                            } else if (parsed < 1) {
                              return 'Must be at least 1';
                            }
                            return null;
                          },
                          onChanged: (_) => setDialogState(() {}),
                        ),
                        if (entered != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              preview == null
                                  ? 'Not valid for the current stock.'
                                  : 'Result: ${selected.stockQuantity} → ${preview.resulting} ${selected.unit} (${preview.delta > 0 ? '+' : ''}${preview.delta})',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<AdjustmentReason>(
                          isExpanded: true,
                          initialValue: reason,
                          decoration: const InputDecoration(
                            labelText: 'Reason',
                            border: OutlineInputBorder(),
                          ),
                          items: reasons
                              .map(
                                (AdjustmentReason r) =>
                                    DropdownMenuItem<AdjustmentReason>(
                                      value: r,
                                      child: Text(r.label),
                                    ),
                              )
                              .toList(),
                          onChanged: (AdjustmentReason? value) {
                            if (value != null) {
                              setDialogState(() => reason = value);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: referenceController,
                          decoration: const InputDecoration(
                            labelText: 'Reference (optional)',
                            hintText: 'e.g. count sheet #12',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: notesController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Notes (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    pendingAdjustmentId ??=
                        'adj-${DateTime.now().microsecondsSinceEpoch}';
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Record adjustment'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || pendingAdjustmentId == null || !mounted) return;
    final int entered = int.parse(quantityController.text.trim());

    try {
      final InventoryMovement movement = await ref
          .read(stockAdjustmentRepositoryProvider)
          .adjustStock(
            businessId: businessId,
            productId: selected.id,
            type: type,
            enteredQuantity: entered,
            reasonCode: reason,
            notes: notesController.text,
            reference: referenceController.text,
            adjustedBy: uid,
            adjustmentId: pendingAdjustmentId!,
          );
      ref.invalidate(productListProvider);
      if (!mounted) return;
      AppSnack.success(
        context,
        'Adjustment recorded: ${movement.previousStock} → '
        '${movement.resultingStock} ${selected.unit}',
      );
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'StockAdjustmentsPage.adjust');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(
          error,
          fallbackMessage: 'We could not record this adjustment.',
        ).userMessage,
      );
    } finally {
      // Dialog exit animation may still reference the controllers.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        quantityController.dispose();
        notesController.dispose();
        referenceController.dispose();
      });
    }
  }
}

/// Live adjustment history for one business. Family-scoped by
/// businessId argument so switching tenants never shows stale rows.
final adjustmentHistoryProvider =
    StreamProvider.family<List<InventoryMovement>, String>((
      Ref ref,
      String businessId,
    ) {
      return ref
          .watch(stockAdjustmentRepositoryProvider)
          .watchAdjustments(businessId: businessId);
    });

String _formatDateTime(DateTime? value) {
  if (value == null) return '—';
  final DateTime local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// One immutable adjustment record in the history list.
class _AdjustmentRow extends StatelessWidget {
  const _AdjustmentRow({required this.movement, required this.product});

  final InventoryMovement movement;
  final Product? product;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AdjustmentType? type = movement.adjustmentType;
    final (String label, Color color) = switch (type) {
      AdjustmentType.increase => ('Increase', scheme.primary),
      AdjustmentType.decrease => ('Decrease', scheme.error),
      AdjustmentType.correction => ('Correction', const Color(0xFFB7791F)),
      null => ('Adjustment', scheme.onSurfaceVariant),
    };
    final String deltaText = movement.quantityDelta > 0
        ? '+${movement.quantityDelta}'
        : '${movement.quantityDelta}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  product?.name ?? movement.productId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  <String>[
                    if (product != null) product!.sku,
                    movement.reasonCode?.label ?? '',
                    if ((movement.reference ?? '').isNotEmpty)
                      'Ref: ${movement.reference}',
                  ].where((String s) => s.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if ((movement.notes ?? '').isNotEmpty)
                  Text(
                    movement.notes!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          Chip(
            label: Text(label),
            labelStyle: TextStyle(color: color, fontSize: 12),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                deltaText,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Text(
                '${movement.previousStock ?? '—'} → ${movement.resultingStock}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                _formatDateTime(movement.createdAt),
                style: theme.textTheme.bodySmall,
              ),
              Text(
                'by ${movement.createdBy}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                '#${movement.id}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
