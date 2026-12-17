
import 'package:flutter/material.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  static const Color green = Color(0xFF287A52);
  static const Color background = Color(0xFFF5F8F6);

  @override
  Widget build(BuildContext context) {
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
              _statisticsGrid(),
              const SizedBox(height: 28),
              _sectionTitle('Sales overview'),
              const SizedBox(height: 14),
              _salesCard(),
              const SizedBox(height: 28),
              _sectionTitle('Recent transactions'),
              const SizedBox(height: 14),
              _transactionsCard(),
              const SizedBox(height: 28),
              _sectionTitle('Inventory alerts'),
              const SizedBox(height: 14),
              _inventoryCard(),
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

  Widget _statisticsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 700
            ? 4
            : constraints.maxWidth > 380
                ? 2
                : 1;

        final cards = [
          _statCard(
            'Today\'s sales',
            'KES 24,850',
            Icons.payments_outlined,
            green,
            '+12.5% vs yesterday',
          ),
          _statCard(
            'Orders today',
            '38',
            Icons.shopping_bag_outlined,
            Colors.blue,
            'Orders received',
          ),
          _statCard(
            'Estimated profit',
            'KES 6,420',
            Icons.trending_up,
            Colors.purple,
            'Today\'s estimate',
          ),
          _statCard(
            'Low-stock items',
            '7',
            Icons.inventory_2_outlined,
            Colors.orange,
            'Require attention',
          ),
        ];

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: columns == 4 ? 1.45 : 1.9,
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 22),
              const Spacer(),
              Icon(
                Icons.more_horiz,
                color: Colors.grey.shade400,
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 5),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF26352B),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _salesCard() {
    final sales = [12.5, 18.5, 14.8, 24.8, 21.0, 28.5, 19.5];
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'KES 24,850',
            style: TextStyle(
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
  }

  Widget _transactionsCard() {
    final transactions = [
      ['MP-1024', 'Jane Wanjiku', 'KES 2,450', 'Completed'],
      ['MP-1023', 'Peter Otieno', 'KES 1,200', 'Completed'],
      ['MP-1022', 'Mary Achieng', 'KES 850', 'Pending'],
    ];

    return Container(
      decoration: _cardDecoration(),
      child: Column(
        children: transactions.map((transaction) {
          final completed = transaction[3] == 'Completed';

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
              transaction[1],
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            subtitle: Text(
              transaction[0],
              style: const TextStyle(fontSize: 11),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  transaction[2],
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                Text(
                  transaction[3],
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
  }

  Widget _inventoryCard() {
    final products = [
      ['Cooking oil (1L)', '3 remaining', Colors.red],
      ['Sugar (2kg)', '5 remaining', Colors.orange],
      ['Rice (5kg)', '6 remaining', Colors.orange],
    ];

    return Container(
      decoration: _cardDecoration(),
      child: Column(
        children: products.map((product) {
          return ListTile(
            leading: const Icon(
              Icons.inventory_2_outlined,
              color: green,
            ),
            title: Text(
              product[0] as String,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            trailing: Text(
              product[1] as String,
              style: TextStyle(
                color: product[2] as Color,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          );
        }).toList(),
      ),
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
    const horizontalPadding = 8.0;
    const verticalPadding = 12.0;

    final chartWidth = size.width - horizontalPadding * 2;
    final chartHeight = size.height - verticalPadding * 2;

    final maxValue = values.reduce((a, b) => a > b ? a : b);

    final points = List.generate(values.length, (index) {
      return Offset(
        horizontalPadding +
            (chartWidth * index / (values.length - 1)),
        size.height -
            verticalPadding -
            (values[index] / (maxValue * 1.2)) * chartHeight,
      );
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
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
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

    final pointPaint = Paint()
      ..color = const Color(0xFF287A52);

    for (final point in points) {
      canvas.drawCircle(point, 4, pointPaint);
      canvas.drawCircle(
        point,
        2,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SalesChartPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}
