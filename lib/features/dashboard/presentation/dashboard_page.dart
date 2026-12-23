import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../features/dashboard/providers/dashboard_providers.dart';
import '../../../features/sales/data/sale_models.dart';
import '../../../models/product.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  static const Color _sidebarDark = Color(0xFF064319);
  static const Color _primaryGreen = Color(0xFF15803D);
  static const Color _brightGreen = Color(0xFF16A34A);
  static const Color _accentOrange = Color(0xFFF97316);
  static const Color _accentBlue = Color(0xFF2563EB);
  static const Color _accentPurple = Color(0xFF9333EA);
  static const Color _bgPage = Color(0xFFF3F6F4);
  static const Color _border = Color(0xFFE5EAE7);
  static const Color _textDark = Color(0xFF111827);
  static const Color _textMuted = Color(0xFF6B7280);

  String _selectedRange = 'Today';
  static const List<String> _ranges = ['Today', '7 Days', '30 Days', 'This Month'];

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(watchProductsProvider);
    final todaySalesAsync = ref.watch(todaySalesProvider);
    final ordersTodayAsync = ref.watch(ordersTodayProvider);
    final estimatedProfitAsync = ref.watch(estimatedProfitProvider);
    final lowStockAsync = ref.watch(lowStockProvider);
    final recentTransactionsAsync = ref.watch(recentTransactionsProvider);
    final salesOverviewAsync = ref.watch(salesOverviewProvider);

    final alertCount = lowStockAsync.value?.length ?? 0;

    return Scaffold(
      backgroundColor: _bgPage,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 600;
            final horizontalPad = isCompact ? 14.0 : 24.0;
            final innerWidth =
                (constraints.maxWidth - horizontalPad * 2).clamp(0.0, double.infinity);

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(horizontalPad, 14, horizontalPad, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TopHeader(alertCount: alertCount),
                  const SizedBox(height: 14),
                  _GreetingBanner(compact: isCompact),
                  const SizedBox(height: 20),
                  const _SectionTitle(
                    icon: Icons.bar_chart_rounded,
                    title: 'Business Overview',
                  ),
                  const SizedBox(height: 12),
                  _StatisticsGrid(
                    todaySales: todaySalesAsync,
                    ordersToday: ordersTodayAsync,
                    estimatedProfit: estimatedProfitAsync,
                    lowStock: lowStockAsync,
                    availableWidth: innerWidth,
                  ),
                  const SizedBox(height: 22),
                  _SalesOverviewCard(
                    salesOverview: salesOverviewAsync,
                    todaySales: todaySalesAsync,
                    selectedRange: _selectedRange,
                    ranges: _ranges,
                    onRangeChanged: (r) => setState(() => _selectedRange = r),
                  ),
                  const SizedBox(height: 22),
                  const _SectionTitle(
                    icon: Icons.receipt_long_rounded,
                    title: 'Recent Transactions',
                  ),
                  const SizedBox(height: 12),
                  _RecentTransactionsCard(
                    recentTransactions: recentTransactionsAsync,
                  ),
                  const SizedBox(height: 22),
                  const _SectionTitle(
                    icon: Icons.inventory_2_outlined,
                    title: 'Inventory Alerts',
                  ),
                  const SizedBox(height: 12),
                  _InventoryAlertsCard(productsAsync: productsAsync),
                  const SizedBox(height: 22),
                  const _SectionTitle(
                    icon: Icons.bolt_rounded,
                    title: 'Quick Actions',
                  ),
                  const SizedBox(height: 12),
                  _QuickActionsGrid(availableWidth: innerWidth),
                  const SizedBox(height: 20),
                  const _BottomFeatureBar(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({required this.alertCount});

  final int alertCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Row(
                children: [
                  Text(
                    'Mambo',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _DashboardPageState._brightGreen,
                      letterSpacing: -0.5,
                    ),
                  ),
                  Text(
                    'Point',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _DashboardPageState._accentOrange,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              Text(
                'Smart POS for Modern Businesses',
                style: TextStyle(
                  fontSize: 11.5,
                  color: _DashboardPageState._textMuted,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFDCFCE7),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFF86EFAC)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.storefront_outlined,
                size: 16,
                color: _DashboardPageState._primaryGreen,
              ),
              SizedBox(width: 6),
              Text(
                'Demo Shop',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _DashboardPageState._primaryGreen,
                ),
              ),
              SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                size: 17,
                color: _DashboardPageState._primaryGreen,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: Colors.white,
              shape: CircleBorder(
                side: BorderSide(color: _DashboardPageState._border),
              ),
              child: InkWell(
                onTap: () {},
                customBorder: const CircleBorder(),
                child: const SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    Icons.notifications_none_rounded,
                    size: 19,
                    color: _DashboardPageState._textDark,
                  ),
                ),
              ),
            ),
            if (alertCount > 0)
              Positioned(
                top: -4,
                right: -3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$alertCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 10),
        const CircleAvatar(
          radius: 19,
          backgroundColor: Color(0xFFE4F0E8),
          child: Icon(
            Icons.person_outline,
            color: _DashboardPageState._primaryGreen,
            size: 20,
          ),
        ),
      ],
    );
  }
}

class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: compact ? 136 : 156),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFDCFCE7),
            Color(0xFFBBF7D0),
            Color(0xFF86EFAC),
          ],
        ),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 18 : 28,
          vertical: compact ? 18 : 22,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Good afternoon!',
                    style: TextStyle(
                      fontSize: compact ? 24 : 32,
                      fontWeight: FontWeight.w800,
                      color: _DashboardPageState._sidebarDark,
                      letterSpacing: -0.6,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Here is what is happening with your shop today.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF1F3A28),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (!compact) ...[
              const _SellTrackGrowBadge(),
              const SizedBox(width: 24),
            ],
            Container(
              width: compact ? 68 : 110,
              height: compact ? 68 : 100,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.point_of_sale_rounded,
                size: 42,
                color: _DashboardPageState._primaryGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SellTrackGrowBadge extends StatelessWidget {
  const _SellTrackGrowBadge();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: -0.06,
          child: Text(
            'Sell. Track. Grow.',
            style: GoogleFonts.caveat(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: _DashboardPageState._sidebarDark,
              height: 1.05,
            ),
          ),
        ),
        const SizedBox(height: 2),
        const SizedBox(
          width: 148,
          height: 12,
          child: CustomPaint(
            painter: _BrushSwooshPainter(
              color: _DashboardPageState._accentOrange,
            ),
          ),
        ),
      ],
    );
  }
}

class _BrushSwooshPainter extends CustomPainter {
  const _BrushSwooshPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(0, size.height * 0.85)
      ..quadraticBezierTo(
        size.width * 0.52,
        size.height * 0.15,
        size.width,
        size.height * 0.35,
      )
      ..quadraticBezierTo(
        size.width * 0.52,
        size.height * 0.42,
        size.width * 0.04,
        size.height * 0.98,
      )
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BrushSwooshPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 20,
          color: _DashboardPageState._brightGreen,
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _DashboardPageState._textDark,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}

class _StatisticsGrid extends StatelessWidget {
  const _StatisticsGrid({
    required this.todaySales,
    required this.ordersToday,
    required this.estimatedProfit,
    required this.lowStock,
    required this.availableWidth,
  });

  final AsyncValue<double> todaySales;
  final AsyncValue<int> ordersToday;
  final AsyncValue<double> estimatedProfit;
  final AsyncValue<List<Product>> lowStock;
  final double availableWidth;

  @override
  Widget build(BuildContext context) {
    const gap = 14.0;
    final cols = availableWidth >= 960 ? 4 : (availableWidth >= 520 ? 2 : 1);
    final cardWidth = (availableWidth - gap * (cols - 1)) / cols;

    final salesText = todaySales.when(
      data: (v) => _formatCurrency(v),
      loading: () => 'Loading...',
      error: (_, __) => 'Error',
    );
    final ordersText = ordersToday.when(
      data: (v) => '$v',
      loading: () => 'Loading...',
      error: (_, __) => 'Error',
    );
    final profitText = estimatedProfit.when(
      data: (v) => _formatCurrency(v),
      loading: () => 'Loading...',
      error: (_, __) => 'Error',
    );
    final lowStockText = lowStock.when(
      data: (v) => '${v.length}',
      loading: () => 'Loading...',
      error: (_, __) => 'Error',
    );

    final cards = [
      _KpiData(
        title: "Today's sales",
        value: salesText,
        subtitle: '+12.5% vs yesterday',
        subtitleColor: _DashboardPageState._brightGreen,
        icon: Icons.payments_outlined,
        iconBg: _DashboardPageState._brightGreen,
        tint: const Color(0xFFECFDF5),
        wave: const Color(0xFFBBF7D0),
      ),
      _KpiData(
        title: 'Orders today',
        value: ordersText,
        subtitle: 'Orders received',
        subtitleColor: _DashboardPageState._accentBlue,
        icon: Icons.shopping_bag_outlined,
        iconBg: _DashboardPageState._accentBlue,
        tint: const Color(0xFFEFF6FF),
        wave: const Color(0xFFBFDBFE),
      ),
      _KpiData(
        title: 'Estimated profit',
        value: profitText,
        subtitle: "Today's estimate",
        subtitleColor: _DashboardPageState._textMuted,
        icon: Icons.trending_up_rounded,
        iconBg: _DashboardPageState._accentOrange,
        tint: const Color(0xFFFFF7ED),
        wave: const Color(0xFFFED7AA),
      ),
      _KpiData(
        title: 'Low-stock items',
        value: lowStockText,
        subtitle: 'Require attention',
        subtitleColor: _DashboardPageState._accentPurple,
        icon: Icons.inventory_2_outlined,
        iconBg: _DashboardPageState._accentPurple,
        tint: const Color(0xFFFAF5FF),
        wave: const Color(0xFFE9D5FF),
      ),
    ];

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: cards
          .map(
            (data) => SizedBox(
              width: cardWidth,
              child: _KpiCard(data: data),
            ),
          )
          .toList(),
    );
  }
}

class _KpiData {
  const _KpiData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.subtitleColor,
    required this.icon,
    required this.iconBg,
    required this.tint,
    required this.wave,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color subtitleColor;
  final IconData icon;
  final Color iconBg;
  final Color tint;
  final Color wave;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.data});

  final _KpiData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 116,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _DashboardPageState._border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white,
                    data.tint.withValues(alpha: 0.55),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -14,
            bottom: -10,
            child: Container(
              width: 112,
              height: 52,
              decoration: BoxDecoration(
                color: data.wave.withValues(alpha: 0.45),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(36),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: data.iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(data.icon, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        data.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: _DashboardPageState._textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: _DashboardPageState._textDark,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: data.subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesOverviewCard extends StatelessWidget {
  const _SalesOverviewCard({
    required this.salesOverview,
    required this.todaySales,
    required this.selectedRange,
    required this.ranges,
    required this.onRangeChanged,
  });

  final AsyncValue<List<double>> salesOverview;
  final AsyncValue<double> todaySales;
  final String selectedRange;
  final List<String> ranges;
  final ValueChanged<String> onRangeChanged;

  static const List<String> _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _DashboardPageState._border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.bar_chart_rounded,
                size: 20,
                color: _DashboardPageState._brightGreen,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Sales Overview',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: _DashboardPageState._textDark,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: ranges.map((range) {
                  final active = range == selectedRange;
                  return ChoiceChip(
                    label: Text(range),
                    selected: active,
                    onSelected: (_) => onRangeChanged(range),
                    selectedColor: _DashboardPageState._primaryGreen,
                    backgroundColor: const Color(0xFFF3F4F6),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : _DashboardPageState._textDark,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                      side: BorderSide.none,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          salesOverview.when(
            data: (sales) {
              if (sales.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'No sales data available yet.',
                    style: TextStyle(color: _DashboardPageState._textMuted),
                  ),
                );
              }

              final latestValue = todaySales.value ?? sales.last;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final stacked = constraints.maxWidth < 720;

                  final highlightPanel = Container(
                    width: stacked ? double.infinity : 210,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _DashboardPageState._brightGreen,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.show_chart_rounded, color: Colors.white),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _formatCurrency(latestValue),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: _DashboardPageState._textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Daily sales performance',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: _DashboardPageState._textMuted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            '↑ +15% vs last week',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _DashboardPageState._primaryGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  final chartArea = Column(
                    children: [
                      SizedBox(
                        height: 175,
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _SalesChartPainter(sales),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          sales.length,
                          (i) => Text(
                            i < _days.length ? _days[i] : 'D${i + 1}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _DashboardPageState._textMuted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );

                  if (stacked) {
                    return Column(
                      children: [
                        highlightPanel,
                        const SizedBox(height: 14),
                        chartArea,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      highlightPanel,
                      const SizedBox(width: 18),
                      Expanded(child: chartArea),
                    ],
                  );
                },
              );
            },
            loading: () => const SizedBox(
              height: 175,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('Failed to load sales overview'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentTransactionsCard extends StatelessWidget {
  const _RecentTransactionsCard({required this.recentTransactions});

  final AsyncValue<List<Sale>> recentTransactions;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _DashboardPageState._border),
      ),
      child: recentTransactions.when(
        data: (transactions) {
          if (transactions.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'No recent transactions yet.',
                style: TextStyle(color: _DashboardPageState._textMuted, fontSize: 13),
              ),
            );
          }

          return Column(
            children: [
              for (var i = 0; i < transactions.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: _DashboardPageState._border),
                _TransactionTile(sale: transactions[i]),
              ],
            ],
          );
        },
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => const Padding(
          padding: EdgeInsets.all(18),
          child: Text('Failed to load transactions'),
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final completed = sale.payment.status == PaymentStatus.completed;
    final statusColor = completed
        ? _DashboardPageState._brightGreen
        : _DashboardPageState._accentOrange;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      leading: const CircleAvatar(
        backgroundColor: Color(0xFFECFDF5),
        child: Icon(
          Icons.receipt_long_outlined,
          color: _DashboardPageState._primaryGreen,
          size: 20,
        ),
      ),
      title: Text(
        sale.soldBy,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13.5,
          color: _DashboardPageState._textDark,
        ),
      ),
      subtitle: Text(
        sale.id,
        style: const TextStyle(
          fontSize: 11.5,
          color: _DashboardPageState._textMuted,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _formatCurrency(sale.total),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: _DashboardPageState._textDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _formatStatus(sale.payment.status),
            style: TextStyle(
              color: statusColor,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryAlertsCard extends StatelessWidget {
  const _InventoryAlertsCard({required this.productsAsync});

  final AsyncValue<List<Product>> productsAsync;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _DashboardPageState._border),
      ),
      child: productsAsync.when(
        data: (products) {
          if (products.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'No inventory items found.',
                style: TextStyle(color: _DashboardPageState._textMuted, fontSize: 13),
              ),
            );
          }

          return Column(
            children: [
              for (var i = 0; i < products.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: _DashboardPageState._border),
                _InventoryProductTile(product: products[i]),
              ],
            ],
          );
        },
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => const Padding(
          padding: EdgeInsets.all(18),
          child: Text('Failed to load inventory'),
        ),
      ),
    );
  }
}

class _InventoryProductTile extends StatelessWidget {
  const _InventoryProductTile({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final isLow = product.stockStatus == StockStatus.lowStock ||
        product.stockStatus == StockStatus.outOfStock;
    final color = isLow
        ? const Color(0xFFDC2626)
        : _DashboardPageState._accentOrange;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      leading: const Icon(
        Icons.inventory_2_outlined,
        color: _DashboardPageState._primaryGreen,
      ),
      title: Text(
        product.name,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
          color: _DashboardPageState._textDark,
        ),
      ),
      trailing: Text(
        '${product.stockQuantity} remaining',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid({required this.availableWidth});

  final double availableWidth;

  static const List<(String, IconData)> _actions = [
    ('Add product', Icons.add_box_outlined),
    ('New sale', Icons.point_of_sale_outlined),
    ('View orders', Icons.receipt_long_outlined),
    ('Manage stock', Icons.inventory_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    const gap = 12.0;
    final cols = availableWidth >= 820 ? 4 : 2;
    final itemWidth = (availableWidth - gap * (cols - 1)) / cols;

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: _actions.map((action) {
        return SizedBox(
          width: itemWidth,
          height: 52,
          child: OutlinedButton.icon(
            onPressed: () {},
            icon: Icon(
              action.$2,
              color: _DashboardPageState._primaryGreen,
              size: 19,
            ),
            label: Text(
              action.$1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _DashboardPageState._textDark,
              ),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: _DashboardPageState._border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _BottomFeatureBar extends StatelessWidget {
  const _BottomFeatureBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _DashboardPageState._border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          const _FeatureItem(
            icon: Icons.verified_user_outlined,
            text: 'Secure & Reliable',
          ),
          const _FeatureItem(
            icon: Icons.bolt_rounded,
            text: 'Fast & Easy to Use',
          ),
          const _FeatureItem(
            icon: Icons.cloud_done_outlined,
            text: 'Access Anywhere',
          ),
          const _FeatureItem(
            icon: Icons.devices_rounded,
            text: 'Web • Android • iOS',
          ),
          ElevatedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: const Text('Start Growing Today'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _DashboardPageState._primaryGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 18,
          color: _DashboardPageState._brightGreen,
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _DashboardPageState._textDark,
          ),
        ),
      ],
    );
  }
}

String _formatCurrency(double amount) => 'KES ${amount.toStringAsFixed(0)}';

String _formatStatus(dynamic status) =>
    status == PaymentStatus.completed ? 'Completed' : 'Pending';

class _SalesChartPainter extends CustomPainter {
  final List<double> values;

  _SalesChartPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    const horizontalPadding = 8.0;
    const verticalPadding = 12.0;

    final chartWidth = size.width - horizontalPadding * 2;
    final chartHeight = size.height - verticalPadding * 2;

    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final scaleMaximum = maxValue > 0 ? maxValue * 1.2 : 1.0;

    final points = List.generate(values.length, (index) {
      final x = values.length == 1
          ? size.width / 2
          : horizontalPadding + chartWidth * index / (values.length - 1);

      final y = size.height -
          verticalPadding -
          (values[index].clamp(0.0, double.infinity) / scaleMaximum) *
              chartHeight;

      return Offset(x, y);
    });

    final gridPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 1;

    for (int i = 0; i < 4; i++) {
      final y = verticalPadding + chartHeight * i / 3;
      canvas.drawLine(
        Offset(horizontalPadding, y),
        Offset(size.width - horizontalPadding, y),
        gridPaint,
      );
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);

    for (int i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      final midpoint = (previous.dx + current.dx) / 2;

      path.cubicTo(
        midpoint,
        previous.dy,
        midpoint,
        current.dy,
        current.dx,
        current.dy,
      );
    }

    final fillPath = Path.from(path)
      ..lineTo(points.last.dx, size.height - verticalPadding)
      ..lineTo(points.first.dx, size.height - verticalPadding)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          _DashboardPageState._brightGreen.withValues(alpha: 0.22),
          _DashboardPageState._brightGreen.withValues(alpha: 0.02),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);

    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = _DashboardPageState._brightGreen
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, linePaint);

    final pointPaint = Paint()..color = _DashboardPageState._brightGreen;

    for (final point in points) {
      canvas.drawCircle(point, 4, pointPaint);
      canvas.drawCircle(point, 2, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _SalesChartPainter oldDelegate) {
    if (oldDelegate.values.length != values.length) {
      return true;
    }

    for (var i = 0; i < values.length; i++) {
      if (oldDelegate.values[i] != values[i]) {
        return true;
      }
    }

    return false;
  }
}