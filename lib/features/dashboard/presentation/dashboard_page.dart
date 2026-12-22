
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/dashboard/providers/dashboard_providers.dart';
import '../../../models/product.dart';
import '../../../features/sales/data/sale_models.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  static const Color green = Color(0xFF287A52);
  static const Color background = Color(0xFFF5F8F6);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch dashboard data streams
    final productsAsync = ref.watch(watchProductsProvider);
    final todaySalesAsync = ref.watch(todaySalesProvider);
    final ordersTodayAsync = ref.watch(ordersTodayProvider);
    final estimatedProfitAsync = ref.watch(estimatedProfitProvider);
    final lowStockAsync = ref.watch(lowStockProvider);
    final recentTransactionsAsync = ref.watch(recentTransactionsProvider);
    final salesOverviewAsync = ref.watch(salesOverviewProvider);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Dashboard',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: Color(0xFF26352B),
          ),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none),
          ),
          const Padding(
            padding: EdgeInsets.only(right: 16),
            child: CircleAvatar(
              backgroundColor: Color(0xFFE4F0E8),
              child: Icon(Icons.person_outline, color: green),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _welcomeSection(),
              const SizedBox(height: 24),
              _sectionTitle('Business overview'),
              const SizedBox(height: 14),
              _statisticsGrid(
                todaySales: todaySalesAsync,
                ordersToday: ordersTodayAsync,
                estimatedProfit: estimatedProfitAsync,
                lowStock: lowStockAsync,
              ),
              const SizedBox(height: 28),
              _sectionTitle('Sales overview'),
              const SizedBox(height: 14),
              _salesCard(salesOverview: salesOverviewAsync),
              const SizedBox(height: 28),
              _sectionTitle('Recent transactions'),
              const SizedBox(height: 14),
              _transactionsCard(recentTransactions: recentTransactionsAsync),
              const SizedBox(height: 28),
              _sectionTitle('Inventory alerts'),
              const SizedBox(height: 14),
              _inventoryCard(productsAsync: productsAsync),
              const SizedBox(height: 28),
              _sectionTitle('Quick actions'),
              const SizedBox(height: 14),
              _quickActions(),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _welcomeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Good afternoon!',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: Color(0xFF26352B),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Here is what is happening with your shop today.',
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: Color(0xFF26352B),
      ),
    );
  }

  Widget _statisticsGrid({
    required AsyncValue<double> todaySales,
    required AsyncValue<int> ordersToday,
    required AsyncValue<double> estimatedProfit,
    required AsyncValue<List<Product>> lowStock,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 700
            ? 4
            : constraints.maxWidth > 380
                ? 2
                : 1;

        // Helper to build a stat card from an AsyncValue
        Widget buildStatCard(AsyncValue<double> value, String title, IconData icon, Color color, String subtitle) {
          return value.when(
            data: (data) => _statCard(
              title,
              'KES ${data.toStringAsFixed(0)}',
              icon,
              color,
              subtitle,
            ),
            loading: () => _statCard(title, 'Loading...', icon, color, subtitle),
            error: (err, stack) => _statCard(title, 'Error', icon, color, subtitle),
          );
        }

        Widget buildStatCardInt(AsyncValue<int> value, String title, IconData icon, Color color, String subtitle) {
          return value.when(
            data: (data) => _statCard(
              title,
              data.toString(),
              icon,
              color,
              subtitle,
            ),
            loading: () => _statCard(title, 'Loading...', icon, color, subtitle),
            error: (err, stack) => _statCard(title, 'Error', icon, color, subtitle),
          );
        }

        final cards = [
          buildStatCard(todaySales, 'Today\'s sales', Icons.payments_outlined, green, '+12.5% vs yesterday'),
          buildStatCardInt(ordersToday, 'Orders today', Icons.shopping_bag_outlined, Colors.blue, 'Orders received'),
          buildStatCard(estimatedProfit, 'Estimated profit', Icons.trending_up, Colors.purple, 'Today\'s estimate'),
          lowStock.when(
            data: (products) => _statCard(
              'Low-stock items',
              '${products.length}',
              Icons.inventory_2_outlined,
              Colors.orange,
              'Require attention',
            ),
            loading: () => _statCard('Low-stock items', 'Loading...', Icons.inventory_2_outlined, Colors.orange, 'Require attention'),
            error: (err, stack) => _statCard('Low-stock items', 'Error', Icons.inventory_2_outlined, Colors.orange, 'Require attention'),
          ),
        ];

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          // Give cards more vertical room, especially on narrow screens.
          childAspectRatio: columns == 4 ? 1.35 : 1.55,
          children: cards,
        );
      },
    );
  }

  Widget _statCard(
    String title,
    String value,
    IconData icon,
    Color color,
    String subtitle,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const Spacer(),
              Icon(
                Icons.more_horiz,
                color: Colors.grey.shade400,
                size: 18,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF26352B),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _salesCard({required AsyncValue<List<double>> salesOverview}) {
    return salesOverview.when(
      data: (sales) {
        final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

        if (sales.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: _cardDecoration(),
            child: const Text('No sales data available yet.'),
          );
        }

        return Container(
          padding: const EdgeInsets.all(18),
          decoration: _cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _formatCurrency(sales.last),
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Daily sales performance',
                style: TextStyle(color: Colors.grey.shade600),
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 150,
                child: CustomPaint(
                  size: const Size(double.infinity, 150),
                  painter: _SalesChartPainter(sales),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: days
                    .map(
                      (day) => Text(
                        day,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => const Center(child: Text('Failed to load sales overview')),
    );
  }

  Widget _transactionsCard({
    required AsyncValue<List<Sale>> recentTransactions,
  }) {
    return recentTransactions.when(
      data: (transactions) {
        return Container(
          decoration: _cardDecoration(),
          child: Column(
            children: transactions.map((transaction) {
              final completed = transaction.payment.status == PaymentStatus.completed;

              return ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE7F2EB),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: green,
                    size: 20,
                  ),
                ),
                title: Text(
                  transaction.soldBy,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                subtitle: Text(
                  transaction.id,
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _formatCurrency(transaction.total),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      _formatStatus(transaction.payment.status),
                      style: TextStyle(
                        color: completed ? green : Colors.orange,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => const Center(child: Text('Failed to load transactions')),
    );
  }

  String _formatCurrency(double amount) {
    return 'KES ${amount.toStringAsFixed(0)}';
  }

  String _formatStatus(dynamic status) {
    if (status == PaymentStatus.completed) {
      return 'Completed';
    }
    return 'Pending';
  }

  Widget _inventoryCard({required AsyncValue<List<Product>> productsAsync}) {
    return productsAsync.when(
      data: (products) {
        return Container(
          decoration: _cardDecoration(),
          child: Column(
            children: products.map((product) {
              final isLow = product.stockStatus == StockStatus.lowStock || product.stockStatus == StockStatus.outOfStock;
              final color = isLow ? Colors.red : Colors.orange;

              return ListTile(
                leading: const Icon(
                  Icons.inventory_2_outlined,
                  color: green,
                ),
                title: Text(
                  product.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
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
            }).toList(),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => const Center(child: Text('Failed to load inventory')),
    );
  }

  Widget _quickActions() {
    final actions = [
      ['Add product', Icons.add_box_outlined],
      ['New sale', Icons.point_of_sale_outlined],
      ['View orders', Icons.receipt_long_outlined],
      ['Manage stock', Icons.inventory_outlined],
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 2.7,
      children: actions.map((action) {
        return OutlinedButton.icon(
          onPressed: () {},
          icon: Icon(
            action[1] as IconData,
            color: green,
            size: 19,
          ),
          label: Text(
            action[0] as String,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF26352B),
            ),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: Colors.grey.shade300),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }).toList(),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.grey.shade200),
    );
  }
}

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
      ..color = Colors.grey.shade200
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
          const Color(0xFF287A52).withOpacity(0.20),
          const Color(0xFF287A52).withOpacity(0.01),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Offset.zero & size);

    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF287A52)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, linePaint);

    final pointPaint = Paint()..color = const Color(0xFF287A52);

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