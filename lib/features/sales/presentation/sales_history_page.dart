import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../features/dashboard/providers/dashboard_providers.dart'
    show watchSalesProvider;
import '../../../features/sales/data/sale_models.dart';

/// Time window used to filter the sales history list.
enum _SalesPeriod { all, today, week, month }

/// Sort order applied to the sales history list.
enum _SalesSort { newest, oldest, totalHigh, totalLow }

/// Sales history page: searchable, sortable, time-filtered list of sales.
///
/// Tapping a sale opens its detail (items, payment, totals).
class SalesHistoryPage extends ConsumerStatefulWidget {
  const SalesHistoryPage({super.key});

  @override
  ConsumerState<SalesHistoryPage> createState() => _SalesHistoryPageState();
}

class _SalesHistoryPageState extends ConsumerState<SalesHistoryPage> {
  _SalesPeriod _period = _SalesPeriod.all;
  _SalesSort _sort = _SalesSort.newest;
  String _query = '';

  bool _matchesPeriod(Sale sale) {
    final createdAt = sale.createdAt;
    if (createdAt == null) return _period == _SalesPeriod.all;
    final now = DateTime.now();
    switch (_period) {
      case _SalesPeriod.all:
        return true;
      case _SalesPeriod.today:
        return createdAt.year == now.year &&
            createdAt.month == now.month &&
            createdAt.day == now.day;
      case _SalesPeriod.week:
        final weekStart = now.subtract(const Duration(days: 7));
        return createdAt.isAfter(weekStart) && createdAt.isBefore(now);
      case _SalesPeriod.month:
        final monthStart = now.subtract(const Duration(days: 30));
        return createdAt.isAfter(monthStart) && createdAt.isBefore(now);
    }
  }

  bool _matchesQuery(Sale sale) {
    if (_query.trim().isEmpty) return true;
    final needle = _query.trim().toLowerCase();
    if (sale.id.toLowerCase().contains(needle)) return true;
    if (sale.soldBy.toLowerCase().contains(needle)) return true;
    if (sale.payment.method.value.toLowerCase().contains(needle)) return true;
    return sale.items.any(
      (item) =>
          item.productName.toLowerCase().contains(needle) ||
          item.sku.toLowerCase().contains(needle),
    );
  }

  int _compare(Sale a, Sale b) {
    switch (_sort) {
      case _SalesSort.newest:
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      case _SalesSort.oldest:
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return aTime.compareTo(bTime);
      case _SalesSort.totalHigh:
        return b.total.compareTo(a.total);
      case _SalesSort.totalLow:
        return a.total.compareTo(b.total);
    }
  }

  List<Sale> _filteredAndSorted(List<Sale> sales) {
    final result = sales
        .where((sale) => _matchesPeriod(sale) && _matchesQuery(sale))
        .toList(growable: false)
      ..sort(_compare);
    return result;
  }

  void _showSaleDetail(BuildContext context, Sale sale) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Sale #${sale.id.substring(0, 8)}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${sale.items.length} item${sale.items.length == 1 ? '' : 's'} '
                '\u2022 ${sale.totalQuantity} unit${sale.totalQuantity == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF6B6B7A)),
              ),
              const SizedBox(height: 12),
              ...sale.items.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${item.sku} \u2022 ${item.unit}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B6B7A),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(item.lineTotal),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 8),
                        Text('x${item.quantity}'),
                      ],
                    ),
                  )),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Text('Total', style: TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    CurrencyFormatter.format(sale.total),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Text('Payment', style: TextStyle(fontSize: 13, color: Color(0xFF6B6B7A))),
                  Text(
                    '${sale.payment.method.label} '
                    '(${CurrencyFormatter.format(sale.payment.amountDue)})',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF6B6B7A)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Text('Sold by', style: TextStyle(fontSize: 13, color: Color(0xFF6B6B7A))),
                  Text(
                    sale.soldBy,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF6B6B7A)),
                  ),
                ],
              ),
              if (sale.createdAt != null) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Text('Date', style: TextStyle(fontSize: 13, color: Color(0xFF6B6B7A))),
                    Text(
                      '${sale.createdAt!.day}/${sale.createdAt!.month}/${sale.createdAt!.year} '
                      '${sale.createdAt!.hour.toString().padLeft(2, '0')}:${sale.createdAt!.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 13, color: Color(0xFF6B6B7A)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodChip(String label, _SalesPeriod value) {
    return FilterChip(
      label: Text(label),
      selected: _period == value,
      onSelected: (_) => setState(() => _period = value),
    );
  }

  Widget _buildSortChip(String label, _SalesSort value) {
    return FilterChip(
      label: Text(label),
      selected: _sort == value,
      onSelected: (_) => setState(() => _sort = value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final salesAsync = ref.watch(watchSalesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales History'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: () {
                setState(() {
                  _query = '';
                  _period = _SalesPeriod.all;
                  _sort = _SalesSort.newest;
                });
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Reset'),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search by sale, product, SKU or cashier',
                prefixIcon: const Icon(Icons.search, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFDCD9ED)),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                const Text('Period: ', style: TextStyle(fontSize: 12, color: Color(0xFF6B6B7A))),
                _buildPeriodChip('All', _SalesPeriod.all),
                _buildPeriodChip('Today', _SalesPeriod.today),
                _buildPeriodChip('This Week', _SalesPeriod.week),
                _buildPeriodChip('This Month', _SalesPeriod.month),
                const SizedBox(width: 16),
                const Text('Sort: ', style: TextStyle(fontSize: 12, color: Color(0xFF6B6B7A))),
                _buildSortChip('Newest', _SalesSort.newest),
                _buildSortChip('Oldest', _SalesSort.oldest),
                _buildSortChip('Total High\u2193', _SalesSort.totalHigh),
                _buildSortChip('Total Low\u2193', _SalesSort.totalLow),
              ],
            ),
          ),
          Expanded(
            child: salesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.error_outline, size: 40),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Unable to load sales history.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        error.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF6B6B7A)),
                      ),
                    ],
                  ),
                ),
              ),
              data: (sales) {
                final filtered = _filteredAndSorted(sales);
                if (filtered.isEmpty) {
                  return Center(
                    child: EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'No sales found',
                      message: _query.isNotEmpty
                          ? 'No sales match your search.'
                          : _period != _SalesPeriod.all
                              ? 'There are no sales in this period.'
                              : 'Sales will appear here once transactions are recorded.',
                    ),
                  );
                }

                final grandTotal = foldedTotal(filtered);

                return Column(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      color: const Color(0xFFF0EFFB),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Text(
                                  'Total',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B6B7A),
                                  ),
                                ),
                                Text(
                                  CurrencyFormatter.format(grandTotal),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Text(
                                  'Transactions',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B6B7A),
                                  ),
                                ),
                                Text(
                                  '${filtered.length}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (context, index) {
                            final sale = filtered[index];
                            return _buildSaleRow(sale);
                          },
                        ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  double foldedTotal(List<Sale> sales) {
    return sales.fold<double>(0, (sum, sale) => sum + sale.total);
  }

  Widget _buildSaleRow(Sale sale) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _showSaleDetail(context, sale),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'Sale #${sale.id.substring(0, 8)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDEDEFF),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            sale.payment.method.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF3735F5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      sale.items.isNotEmpty
                          ? sale.items.map((i) => i.productName).join(', ')
                          : '\u2014',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B6B7A),
                      ),
                    ),
                    if (sale.createdAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${sale.createdAt!.day}/${sale.createdAt!.month}/${sale.createdAt!.year} '
                        '${sale.createdAt!.hour.toString().padLeft(2, '0')}:${sale.createdAt!.minute.toString().padLeft(2, '0')} '
                        '\u2022 ${sale.soldBy}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF9B9BAB),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    CurrencyFormatter.format(sale.total),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${sale.totalQuantity} unit${sale.totalQuantity == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9B9BAB),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, size: 18, color: Color(0xFF9B9BAB)),
            ],
          ),
        ),
      ),
    );
  }
}
