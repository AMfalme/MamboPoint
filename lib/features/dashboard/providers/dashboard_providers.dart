import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../features/auth/providers/session_providers.dart';
import '../../../features/sales/data/sale_models.dart';
import '../../../models/product.dart';
import '../data/dashboard_repository.dart';

/// Dashboard repository behind a provider, so tests can swap in a stub.
final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return DashboardRepository(ref.watch(firestoreProvider));
});

/// All sales for the active business, newest first.
///
/// Surfaces an error state when there is no active business (customer,
/// signed out, or new owner without a business).
final watchSalesProvider = StreamProvider<List<Sale>>((ref) {
  final businessId = ref.watch(requireBusinessIdProvider);
  return ref.read(dashboardRepositoryProvider).watchSales(businessId);
});

/// All products for the active business.
final watchProductsProvider = StreamProvider<List<Product>>((ref) {
  final businessId = ref.watch(requireBusinessIdProvider);
  return ref.read(dashboardRepositoryProvider).watchProducts(businessId);
});

/// Returns `true` when [sale] was created today (local device time).
bool _isToday(Sale sale) {
  final createdAt = sale.createdAt;
  if (createdAt == null) return false;
  final now = DateTime.now();
  return createdAt.year == now.year &&
      createdAt.month == now.month &&
      createdAt.day == now.day;
}

/// Returns midnight local time for [day].
DateTime _startOfDay(DateTime day) => DateTime(day.year, day.month, day.day);

/// Computes daily sales totals for the last [days] days (index 0 = today).
List<double> _dailySales(List<Sale> sales, int days) {
  final now = DateTime.now();
  final result = List<double>.filled(days, 0);
  for (var i = 0; i < days; i++) {
    final dayStart = _startOfDay(now.subtract(Duration(days: i)));
    final dayEnd = dayStart.add(const Duration(days: 1));
    for (final sale in sales) {
      final createdAt = sale.createdAt;
      if (createdAt == null) continue;
      if (createdAt.isAfter(dayStart) && createdAt.isBefore(dayEnd)) {
        result[i] += sale.total;
      }
    }
  }
  return result;
}

/// Estimates gross profit for [todaySales] by matching each sale item to
/// its product (for purchase price). Products not found contribute
/// revenue only (purchase price treated as 0).
double _estimatedProfit(List<Sale> todaySales, List<Product> products) {
  var profit = 0.0;
  for (final sale in todaySales) {
    for (final item in sale.items) {
      final product = products.firstWhere(
        (p) => p.id == item.productId,
        orElse: () => Product(
          id: item.productId,
          name: '',
          sku: '',
          purchasePrice: 0,
          sellingPrice: 0,
        ),
      );
      profit += (item.unitPrice - product.purchasePrice) * item.quantity;
    }
  }
  return profit;
}

/// Returns products whose stock is low or out of stock.
List<Product> _lowStockProducts(List<Product> products) {
  return products
      .where(
        (p) =>
            p.stockStatus == StockStatus.lowStock ||
            p.stockStatus == StockStatus.outOfStock,
      )
      .toList(growable: false);
}

/// Returns the most recent [limit] sales (already newest-first from the
/// repository).
List<Sale> _recentTransactions(List<Sale> sales, {int limit = 10}) {
  return sales.take(limit).toList(growable: false);
}

/// Today's sales total in KES.
final todaySalesProvider = StreamProvider<double>((ref) {
  final salesAsync = ref.watch(watchSalesProvider);
  return salesAsync.when(
    data: (sales) {
      final todaySales = sales.where(_isToday).toList();
      final total =
          todaySales.fold<double>(0, (sum, sale) => sum + sale.total);
      return Stream<double>.value(total);
    },
    loading: () => Stream<double>.value(0),
    error: (_, __) => Stream<double>.value(0),
  );
});

/// Number of orders (sales) placed today.
final ordersTodayProvider = StreamProvider<int>((ref) {
  final salesAsync = ref.watch(watchSalesProvider);
  return salesAsync.when(
    data: (sales) {
      final count = sales.where(_isToday).length;
      return Stream<int>.value(count);
    },
    loading: () => Stream<int>.value(0),
    error: (_, __) => Stream<int>.value(0),
  );
});

/// Estimated gross profit for today's sales (KES).
final estimatedProfitProvider = StreamProvider<double>((ref) {
  final salesAsync = ref.watch(watchSalesProvider);
  final productsAsync = ref.watch(watchProductsProvider);
  return salesAsync.when(
    data: (sales) {
      return productsAsync.when(
        data: (products) {
          final todaySales = sales.where(_isToday).toList();
          final profit = _estimatedProfit(todaySales, products);
          return Stream<double>.value(profit);
        },
        loading: () => Stream<double>.value(0),
        error: (_, __) => Stream<double>.value(0),
      );
    },
    loading: () => Stream<double>.value(0),
    error: (_, __) => Stream<double>.value(0),
  );
});

/// Products that are low on stock or out of stock.
final lowStockProvider = StreamProvider<List<Product>>((ref) {
  final productsAsync = ref.watch(watchProductsProvider);
  return productsAsync.when(
    data: (products) {
      final low = _lowStockProducts(products);
      return Stream<List<Product>>.value(low);
    },
    loading: () => Stream<List<Product>>.value(const <Product>[]),
    error: (_, __) => Stream<List<Product>>.value(const <Product>[]),
  );
});

/// Daily sales totals for the last 7 days (index 0 = today), for the
/// sales overview chart.
final salesOverviewProvider = StreamProvider<List<double>>((ref) {
  final salesAsync = ref.watch(watchSalesProvider);
  return salesAsync.when(
    data: (sales) {
      final daily = _dailySales(sales, 7);
      return Stream<List<double>>.value(daily);
    },
    loading: () => Stream<List<double>>.value(List<double>.filled(7, 0)),
    error: (_, __) => Stream<List<double>>.value(List<double>.filled(7, 0)),
  );
});

/// The most recent transactions (sales), newest first.
final recentTransactionsProvider = StreamProvider<List<Sale>>((ref) {
  final salesAsync = ref.watch(watchSalesProvider);
  return salesAsync.when(
    data: (sales) {
      final recent = _recentTransactions(sales);
      return Stream<List<Sale>>.value(recent);
    },
    loading: () => Stream<List<Sale>>.value(const <Sale>[]),
    error: (_, __) => Stream<List<Sale>>.value(const <Sale>[]),
  );
});
