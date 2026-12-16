import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_destination.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/category.dart';
import '../../../models/product.dart';
import '../domain/product_list_state.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';
import 'edit_product_page.dart';
import 'product_details_page.dart';

/// Read-only stock levels for the active business.
///
/// Quantities come from the SAME product documents the POS checkout,
/// transaction panel and Stock Overview read (`stockQuantity` +
/// `lowStockThreshold` -> [Product.stockStatus]) via the shared
/// [productListProvider] paging state. This page only refines the
/// already-loaded catalogue in memory (search / category / stock
/// status / quantity sort); it never writes stock. Adjustments happen
/// on the Stock Adjustments page through the movement transaction.
///
/// Valuation uses `purchasePrice * stockQuantity` only over products
/// that carry a cost; a missing cost contributes 0 and is counted, so
/// the figure is never presented as more reliable than the data is.
class StockLevelsPage extends ConsumerStatefulWidget {
  const StockLevelsPage({super.key, this.onSelectDestination});

  /// Optional host navigation (e.g. to Stock Adjustments with nothing
  /// prefilled). Null hides cross-page shortcuts that need a host.
  final void Function(AppDestination destination)? onSelectDestination;

  @override
  ConsumerState<StockLevelsPage> createState() => _StockLevelsPageState();
}

enum _StockStatusFilter { all, inStock, lowStock, outOfStock }

enum _QuantitySort { ascending, descending, name }

class _StockLevelsPageState extends ConsumerState<StockLevelsPage> {
  final TextEditingController _searchController = TextEditingController();
  _StockStatusFilter _statusFilter = _StockStatusFilter.all;
  _QuantitySort _sort = _QuantitySort.ascending;
  String? _categoryId;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesStatus(Product product) => switch (_statusFilter) {
    _StockStatusFilter.all => true,
    _StockStatusFilter.inStock => product.stockStatus == StockStatus.inStock,
    _StockStatusFilter.lowStock => product.stockStatus == StockStatus.lowStock,
    _StockStatusFilter.outOfStock =>
      product.stockStatus == StockStatus.outOfStock,
  };

  List<Product> _refine(List<Product> products) {
    final List<Product> filtered = products.where((Product p) {
      if (_categoryId != null && p.categoryId != _categoryId) return false;
      if (!_matchesStatus(p)) return false;
      if (_query.isNotEmpty && !p.matchesQuery(_query)) return false;
      return true;
    }).toList();
    switch (_sort) {
      case _QuantitySort.ascending:
        filtered.sort(
          (a, b) => a.stockQuantity.compareTo(b.stockQuantity) != 0
              ? a.stockQuantity.compareTo(b.stockQuantity)
              : a.nameLower.compareTo(b.nameLower),
        );
      case _QuantitySort.descending:
        filtered.sort(
          (a, b) => b.stockQuantity.compareTo(a.stockQuantity) != 0
              ? b.stockQuantity.compareTo(a.stockQuantity)
              : a.nameLower.compareTo(b.nameLower),
        );
      case _QuantitySort.name:
        filtered.sort((a, b) => a.nameLower.compareTo(b.nameLower));
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<ProductListState> listState = ref.watch(
      productListProvider,
    );
    final AsyncValue<List<Category>> categories = ref.watch(categoriesProvider);
    final bool canManage = ref.watch(canManageProductsProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(productListProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        children: <Widget>[
          Text(
            'Stock Levels',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            'Current on-hand quantities per product in this business.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildFilters(context, categories),
          const SizedBox(height: AppSpacing.md),
          _buildBody(context, listState, canManage),
        ],
      ),
    );
  }

  Widget _buildFilters(
    BuildContext context,
    AsyncValue<List<Category>> categories,
  ) {
    final List<Category> items = categories.value ?? const <Category>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _searchController,
          decoration: const InputDecoration(
            hintText: 'Search by name, SKU or barcode...',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
          onChanged: (String value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            DropdownButton<String?>(
              value: _categoryId,
              hint: const Text('All categories'),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All categories'),
                ),
                for (final Category c in items)
                  DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
              ],
              onChanged: (String? value) => setState(() => _categoryId = value),
            ),
            for (final _StockStatusFilter filter in _StockStatusFilter.values)
              ChoiceChip(
                label: Text(switch (filter) {
                  _StockStatusFilter.all => 'All stock',
                  _StockStatusFilter.inStock => 'In stock',
                  _StockStatusFilter.lowStock => 'Low stock',
                  _StockStatusFilter.outOfStock => 'Out of stock',
                }),
                selected: _statusFilter == filter,
                onSelected: (_) => setState(() => _statusFilter = filter),
              ),
            DropdownButton<_QuantitySort>(
              value: _sort,
              items: const <DropdownMenuItem<_QuantitySort>>[
                DropdownMenuItem(
                  value: _QuantitySort.ascending,
                  child: Text('Quantity: low to high'),
                ),
                DropdownMenuItem(
                  value: _QuantitySort.descending,
                  child: Text('Quantity: high to low'),
                ),
                DropdownMenuItem(
                  value: _QuantitySort.name,
                  child: Text('Name A-Z'),
                ),
              ],
              onChanged: (_QuantitySort? value) {
                if (value != null) setState(() => _sort = value);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncValue<ProductListState> listState,
    bool canManage,
  ) {
    if (listState.hasError && !listState.hasValue) {
      return Card(
        child: ErrorState(
          message: mapError(
            listState.error!,
            fallbackMessage: ErrorMessages.loadProducts,
          ).userMessage,
          onRetry: () =>
              unawaited(ref.read(productListProvider.notifier).refresh()),
        ),
      );
    }
    if (listState.isLoading && !listState.hasValue) {
      return const Card(child: SkeletonRows(rows: 6));
    }
    final ProductListState? state = listState.value;
    if (state == null) {
      return const Card(child: SkeletonRows(rows: 4));
    }

    final List<Product> all = state.products;
    final List<Product> refined = _refine(all);
    final int inStock = all
        .where((Product p) => p.stockStatus == StockStatus.inStock)
        .length;
    final int lowStock = all
        .where((Product p) => p.stockStatus == StockStatus.lowStock)
        .length;
    final int outOfStock = all
        .where((Product p) => p.stockStatus == StockStatus.outOfStock)
        .length;
    double valuation = 0;
    int missingCost = 0;
    for (final Product p in all) {
      if (p.purchasePrice > 0) {
        valuation += p.purchasePrice * p.stockQuantity;
      } else if (p.stockQuantity > 0) {
        missingCost++;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            _SummaryChip(label: 'Active products', value: '${all.length}'),
            _SummaryChip(label: 'In stock', value: '$inStock'),
            _SummaryChip(label: 'Low stock', value: '$lowStock'),
            _SummaryChip(label: 'Out of stock', value: '$outOfStock'),
            _SummaryChip(
              label: 'Stock value (cost)',
              value: CurrencyFormatter.format(valuation),
            ),
          ],
        ),
        if (missingCost > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              '$missingCost stocked product(s) have no purchase price and are excluded from the valuation.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        if (refined.isEmpty)
          Card(
            child: EmptyState(
              icon: Icons.inventory_2_outlined,
              title: all.isEmpty ? 'No products yet' : 'No matches',
              message: all.isEmpty
                  ? 'Products you add will appear here with their stock levels.'
                  : 'Try a different search or filter.',
              actionLabel: all.isNotEmpty ? 'Clear filters' : null,
              onAction: all.isNotEmpty
                  ? () => setState(() {
                      _query = '';
                      _searchController.clear();
                      _categoryId = null;
                      _statusFilter = _StockStatusFilter.all;
                    })
                  : null,
              actionIcon: Icons.filter_alt_off_outlined,
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                for (int i = 0; i < refined.length; i++) ...<Widget>[
                  _StockLevelRow(
                    product: refined[i],
                    canManage: canManage,
                    onOpen: () => _openProduct(refined[i]),
                    onEdit: canManage ? () => _openEdit(refined[i]) : null,
                    onAdjust: widget.onSelectDestination != null
                        ? () => widget.onSelectDestination!(
                            AppDestination.stockAdjustments,
                          )
                        : null,
                  ),
                  if (i != refined.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        if (state.canLoadMore) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Center(
            child: OutlinedButton.icon(
              onPressed: state.isLoadingMore
                  ? null
                  : () => unawaited(
                      ref.read(productListProvider.notifier).loadMore(),
                    ),
              icon: state.isLoadingMore
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.expand_more, size: 18),
              label: Text(state.isLoadingMore ? 'Loading...' : 'Load more'),
            ),
          ),
        ],
      ],
    );
  }

  void _openProduct(Product product) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext _) => ProductDetailsPage(product: product),
      ),
    );
  }

  void _openEdit(Product product) {
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (BuildContext _) =>
                EditProductPage(product: product, onProductUpdated: () {}),
          ),
        )
        .then((_) {
          if (!mounted) return;
          unawaited(ref.read(productListProvider.notifier).refresh());
        });
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Chip(
      label: RichText(
        text: TextSpan(
          style: theme.textTheme.labelLarge,
          children: <TextSpan>[
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      visualDensity: VisualDensity.comfortable,
    );
  }
}

String _formatDate(DateTime? value) {
  if (value == null) return '—';
  final DateTime local = value.toLocal();
  final String month = local.month.toString().padLeft(2, '0');
  final String day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

/// One product's stock line. Read-only: actions navigate (details /
/// edit / adjustments page) but never mutate stock here.
class _StockLevelRow extends StatelessWidget {
  const _StockLevelRow({
    required this.product,
    required this.canManage,
    required this.onOpen,
    required this.onEdit,
    required this.onAdjust,
  });

  final Product product;
  final bool canManage;
  final VoidCallback onOpen;
  final VoidCallback? onEdit;
  final VoidCallback? onAdjust;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final StockStatus status = product.stockStatus;
    final (String label, Color color) = switch (status) {
      StockStatus.inStock => ('In stock', scheme.primary),
      StockStatus.lowStock => ('Low stock', const Color(0xFFB7791F)),
      StockStatus.outOfStock => ('Out of stock', scheme.error),
    };

    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: <Widget>[
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${product.sku}'
                    '${product.barcode != null ? ' · ${product.barcode}' : ''}'
                    ' · ${product.categoryLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${CurrencyFormatter.formatQuantity(product.stockQuantity)} ${product.unit}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                'Reorder ≤ ${product.lowStockThreshold}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Chip(
              label: Text(label),
              labelStyle: TextStyle(color: color, fontSize: 12),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              _formatDate(product.updatedAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (onAdjust != null)
              IconButton(
                tooltip: 'Adjust stock',
                icon: const Icon(Icons.tune_rounded, size: 18),
                onPressed: onAdjust,
              ),
            if (canManage && onEdit != null)
              IconButton(
                tooltip: 'Edit product',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onEdit,
              ),
          ],
        ),
      ),
    );
  }
}
