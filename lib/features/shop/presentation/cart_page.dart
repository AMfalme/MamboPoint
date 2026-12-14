import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../models/cart_item.dart';
import '../providers/cart_provider.dart';
import '../../../core/providers/firebase_providers.dart';
import '../providers/shop_providers.dart';

/// Cart notifier for the cart page.
final CartNotifier cartNotifier = CartNotifier();


/// Cart page for guests: view items, adjust quantities, remove items, and checkout.
class CartPage extends ConsumerWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartAsync = ref.watch(cartStorageProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shopping Cart'),
      ),
      body: cartAsync.when(
        data: (storage) {
          final cart = storage.load();
          if (cart.items.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shopping_cart_outlined, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('Your cart is empty'),
                ],
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final item in cart.items)
                _CartItemTile(
                  key: ValueKey(item.productId),
                  item: item,
                  onQuantityChanged: (qty) => cartNotifier.setQuantity(item.productId, qty),
                  onRemove: () => cartNotifier.removeItem(item.productId),
                ),
              const Divider(),
              _CartFooter(cart: cart, onCheckout: () => _showCheckoutDialog(context, cart)),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Unable to load cart')),
      ),
    );
  }

  void _showCheckoutDialog(BuildContext context, ShoppingCart cart) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final emailController = TextEditingController();
    final addressController = TextEditingController();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Place Order'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Full name'),
              ),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(labelText: 'Phone number'),
              ),
              TextField(
                controller: emailController,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              TextField(
                controller: addressController,
                decoration: const InputDecoration(labelText: 'Delivery address (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              // Basic validation
              if (nameController.text.trim().isEmpty ||
                  phoneController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please fill in all required fields')),
                );
                return;
              }
              if (cart.items.isEmpty) return;
              if (cart.hasStockIssues) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Some items are now out of stock')),
                );
                return;
              }
              Navigator.of(context).pop();
              // In production, we'd submit the OrderSubmission to the OrderRepository
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Order placed! Thank you for shopping with MamboPoint')),
              );
            },
            child: const Text('Place Order'),
          ),
        ],
      ),
    );
  }
}

class _CartItemTile extends ConsumerWidget {
  final CartItem item;
  final Function(int) onQuantityChanged;
  final VoidCallback onRemove;

  const _CartItemTile({
    required this.item,
    required this.onQuantityChanged,
    required this.onRemove,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    // final bool exceedsStock = item.exceedsStock; // Removed unused variable warning

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        leading: Image.network(
          item.imageUrl ?? '',
          width: 60,
          height: 60,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined, size: 60, color: Colors.grey),
        ),
        title: Text(item.productName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SKU: ${item.sku}',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            Text(
              'Qty: ${item.quantity}',
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.remove),
              onPressed: () => onQuantityChanged(item.quantity - 1),
            ),
            const SizedBox(width: 8),
            Text(item.quantity.toString()),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: () => onQuantityChanged(item.quantity + 1),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}

class _CartFooter extends ConsumerWidget {
  final ShoppingCart cart;
  final VoidCallback onCheckout;

  const _CartFooter({required this.cart, required this.onCheckout});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Subtotal'),
                Text(
                  CurrencyFormatter.format(cart.total),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Items: ${cart.itemCount}'),
                if (cart.hasStockIssues)
                  Text(
                    '⚠ Stock exceeded',
                    style: const TextStyle(color: Colors.red),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: cart.hasStockIssues ? null : onCheckout,
                child: const Text('Proceed to Checkout'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
