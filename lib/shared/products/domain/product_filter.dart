import 'package:flutter/foundation.dart';

import '../../../models/product.dart';

// Shared filter enums used by both POS and storefront

enum ProductStatusFilter {
  all('All'),
  active('Active'),
  inactive('Inactive');

  const ProductStatusFilter(this.label);

  final String label;

  bool? get isActiveValue => switch (this) {
    ProductStatusFilter.all => null,
    ProductStatusFilter.active => true,
    ProductStatusFilter.inactive => false,
  };
}

enum ProductStockFilter {
  all('All'),
  inStock('In Stock'),
  lowStock('Low Stock'),
  outOfStock('Out of Stock');

  const ProductStockFilter(this.label);

  final String label;

  bool matches(Product product) => switch (this) {
    ProductStockFilter.all => true,
    ProductStockFilter.inStock => product.stockStatus == StockStatus.inStock,
    ProductStockFilter.lowStock => product.stockStatus == StockStatus.lowStock,
    ProductStockFilter.outOfStock =>
      product.stockStatus == StockStatus.outOfStock,
  };
}

enum ProductSortOrder {
  recentlyUpdated('Recently updated'),
  nameAscending('Name (A to Z)'),
  sellingPriceDescending('Selling price (high to low)'),
  sellingPriceAscending('Selling price (low to high)'),
  stockAscending('Stock (low to high)');

  const ProductSortOrder(this.label);

  final String label;

  String get firestoreField => switch (this) {
    ProductSortOrder.recentlyUpdated => 'updatedAt',
    ProductSortOrder.nameAscending => 'nameLower',
    ProductSortOrder.sellingPriceDescending => 'sellingPrice',
    ProductSortOrder.sellingPriceAscending => 'sellingPrice',
    ProductSortOrder.stockAscending => 'stockQuantity',
  };

  bool get descending => switch (this) {
    ProductSortOrder.recentlyUpdated => true,
    ProductSortOrder.sellingPriceDescending => true,
    ProductSortOrder.nameAscending => false,
    ProductSortOrder.sellingPriceAscending => false,
    ProductSortOrder.stockAscending => false,
  };

  ProductSortOrder? get tieBreaker => this == ProductSortOrder.nameAscending
      ? null
      : ProductSortOrder.nameAscending;
}

@immutable
class ProductFilter {
  const ProductFilter({
    this.query = '',
    this.categoryId,
    this.status = ProductStatusFilter.all,
    this.stock = ProductStockFilter.all,
    this.sort = ProductSortOrder.recentlyUpdated,
  });

  final String query;
  final String? categoryId;
  final ProductStatusFilter status;
  final ProductStockFilter stock;
  final ProductSortOrder sort;

  String get normalizedQuery => query.trim().toLowerCase();

  bool get hasQuery => normalizedQuery.isNotEmpty;

  bool get hasAnyFilter =>
      hasQuery ||
      categoryId != null ||
      status != ProductStatusFilter.all ||
      stock != ProductStockFilter.all;

  int get activeFilterCount =>
      (categoryId != null ? 1 : 0) +
      (status != ProductStatusFilter.all ? 1 : 0) +
      (stock != ProductStockFilter.all ? 1 : 0);

  ProductFilter withQuery(String value) => ProductFilter(
    query: value,
    categoryId: categoryId,
    status: status,
    stock: stock,
    sort: sort,
  );

  ProductFilter withCategory(String? value) => ProductFilter(
    query: query,
    categoryId: value,
    status: status,
    stock: stock,
    sort: sort,
  );

  ProductFilter withStatus(ProductStatusFilter value) => ProductFilter(
    query: query,
    categoryId: categoryId,
    status: value,
    stock: stock,
    sort: sort,
  );

  ProductFilter withStock(ProductStockFilter value) => ProductFilter(
    query: query,
    categoryId: categoryId,
    status: status,
    stock: value,
    sort: sort,
  );

  ProductFilter withSort(ProductSortOrder value) => ProductFilter(
    query: query,
    categoryId: categoryId,
    status: status,
    stock: stock,
    sort: value,
  );

  ProductFilter cleared() => ProductFilter(sort: sort);

  bool matches(Product product) {
    if (hasQuery && !product.matchesQuery(normalizedQuery)) return false;

    if (categoryId != null && product.categoryId != categoryId) return false;

    switch (status) {
      case ProductStatusFilter.all:
        break;
      case ProductStatusFilter.active:
        if (!product.isActive) return false;
      case ProductStatusFilter.inactive:
        if (product.isActive) return false;
    }

    if (!stock.matches(product)) return false;

    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProductFilter &&
          other.query == query &&
          other.categoryId == categoryId &&
          other.status == status &&
          other.stock == stock &&
          other.sort == sort;

  @override
  int get hashCode => Object.hash(query, categoryId, status, stock, sort);

  @override
  String toString() =>
      'ProductFilter(query: $query, categoryId: $categoryId, '
      'status: ${status.name}, stock: ${stock.name}, sort: ${sort.name})';
}
