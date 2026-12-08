import 'package:flutter/material.dart';

import '../widgets/app_snack.dart';
import '../../core/navigation/app_destination.dart';
import '../../models/product.dart';
import '../../features/products/presentation/add_product_page.dart';
import '../../features/products/presentation/edit_product_page.dart';
import '../../features/products/presentation/product_details_page.dart';
import '../../features/products/presentation/products_page.dart';

/// Review entry point around [ProductsPage].
///
/// Supplies the navigation callbacks the list screen leaves optional, so the
/// preview exercises the full shell (including the "Add Product" action).
/// Real navigation lands with the form/details phases; until then each action
/// explains itself with a toast so nothing looks dead.
class PreviewProductsPage extends StatelessWidget {
  const PreviewProductsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ProductsPage(
      onAddProduct: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AddProductPage()),
        ),
      onViewProduct: (Product product) => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ProductDetailsPage(product: product)),
        ),
      onEditProduct: (Product product) => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => EditProductPage(product: product, onProductUpdated: () {})),
        ),
      onToggleActive: (Product product) => AppSnack.info(context, 'Status changes disabled in review build'),
      onCheckout: () => AppSnack.info(context, 'Payment lands with Sales'),
      onSelectDestination: (AppDestination destination) => AppSnack.info(context, '${destination.label} lands later'),
    );
  }
}
