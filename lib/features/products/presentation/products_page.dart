import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/app_destination.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../features/auth/providers/session_providers.dart';
import '../../../features/cart/presentation/widgets/payment_dialog.dart';
import '../../../features/cart/presentation/widgets/transaction_panel.dart';
import '../../../features/cart/providers/cart_provider.dart';
import '../../../features/products/presentation/add_product_page.dart';
import '../../../features/products/presentation/edit_product_page.dart';
import '../../../features/products/presentation/product_details_page.dart';
import '../../../features/sales/data/sale_models.dart';
import '../../../features/sales/providers/sale_providers.dart';
import '../../../models/business.dart';
import '../../../models/product.dart';
import '../domain/product_list_state.dart';
import '../providers/product_list_provider.dart';
import 'widgets/product_card.dart';
import 'widgets/product_filters.dart';
import 'widgets/product_grid.dart';
import 'widgets/product_table.dart';
import 'widgets/product_view_toggle.dart';

/// Product Management list screen.
///
/// Uses the global AppShell provided by the application.
///
/// Product data and filtering are managed by [productListProvider].
/// This page owns only presentation state and local navigation.
class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({
    super.key,
    this.onAddProduct,
    this.onViewProduct,
    this.onEditProduct,
    this.onToggleActive,
    this.onDelete,
    this.onCheckout,
    this.onSelectDestination,
    this.showSidebar = true,
    this.showTransaction = true,
    this.showAddProduct = true,
  });

  final VoidCallback? onAddProduct;
  final ValueChanged<Product>? onViewProduct;
  final ValueChanged<Product>? onEditProduct;
  final ValueChanged<Product>? onToggleActive;

  /// Soft-delete (deactivate) a product after confirmation. When null,
  /// the internal handler (confirmation dialog + writer) is used.
  final ValueChanged<Product>? onDelete;

  /// Raised by PAY NOW. Left null, the button renders disabled.
  final VoidCallback? onCheckout;

  /// Retained for constructor compatibility.
  ///
  /// Global destination navigation is now handled by MyApp.
  final ValueChanged<AppDestination>? onSelectDestination;

  /// Retained for constructor compatibility.
  ///
  /// Sidebar visibility is controlled by the shared AppShell.
  final bool showSidebar;

  /// Whether the transaction panel should be displayed.
  final bool showTransaction;

  /// Whether to show the Add Product button.
  final bool showAddProduct;

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final TextEditingController _searchController = TextEditingController();

  /// Current product presentation mode.
  ProductViewMode _viewMode = ProductViewMode.grid;

  /// Whether the transaction panel is minimized.
  bool _transactionCollapsed = false;

  /// True while a checkout transaction is in flight (double-submit guard).
  bool _isCheckingOut = false;

  /// Idempotency key for the in-flight checkout attempt. Generated when
  /// PAY NOW is pressed and reused only by retries of that same press,
  /// so the repository's transaction can return the original sale
  /// instead of double-decrementing stock.
  String? _pendingSaleId;

  /// Internal navigation handlers used when external callbacks
  /// are not supplied.
  ValueChanged<Product>? _internalOnViewProduct;
  ValueChanged<Product>? _internalOnEditProduct;
  ValueChanged<Product>? _internalOnToggleActive;
  ValueChanged<Product>? _internalOnDelete;

  @override
  void initState() {
    super.initState();

    _internalOnViewProduct = _navigateToProductDetails;
    _internalOnEditProduct = _navigateToEditProductWithRefresh;
    _internalOnToggleActive = _toggleProductActiveInternal;
    _internalOnDelete = _deleteProductInternal;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<ProductListState> listState = ref.watch(
      productListProvider,
    );

    final bool canManage = ref.watch(canManageProductsProvider);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool hasItems = !ref.watch(cartIsEmptyProvider);

        final bool showTransaction = widget.showTransaction && hasItems;

        final bool inline =
            showTransaction &&
            constraints.maxWidth >= AppBreakpoints.transactionInlineMinWidth;

        final Widget row = Row(
          children: <Widget>[
            Expanded(child: _buildPage(context, listState, canManage)),
            if (inline) _buildTransactionPanel(),
          ],
        );

        if (!showTransaction || inline) {
          return row;
        }

        return Stack(
          children: <Widget>[
            row,
            if (_transactionCollapsed)
              Align(
                alignment: Alignment.centerRight,
                child: _buildTransactionPanel(),
              )
            else
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 24,
                        spreadRadius: -2,
                        offset: const Offset(-8, 0),
                      ),
                    ],
                  ),
                  child: _buildTransactionPanel(),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Transaction panel or its collapsed rail.
  Widget _buildTransactionPanel() {
    if (_transactionCollapsed) {
      return TransactionRail(
        onExpand: () {
          setState(() => _transactionCollapsed = false);
        },
      );
    }

    return TransactionPanel(
      // External hosts may supply their own checkout; otherwise the
      // internal Firestore-backed handler runs.
      onCheckout: widget.onCheckout ?? _completeSaleInternal,
      isCheckingOut: _isCheckingOut,
      onToggleCollapsed: () {
        setState(() => _transactionCollapsed = true);
      },
    );
  }

  /// Page body: heading, filters and product list.
  Widget _buildPage(
    BuildContext context,
    AsyncValue<ProductListState> listState,
    bool canManage,
  ) {
    final ThemeData theme = Theme.of(context);

    return RefreshIndicator(
      color: theme.colorScheme.primary,
      backgroundColor: theme.colorScheme.surface,
      onRefresh: () {
        return ref.read(productListProvider.notifier).refresh();
      },
      child: ListView(
        // AppShell already provides horizontal page padding.
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _PageHeader(
                    onAddProduct: widget.onAddProduct ?? _navigateToAddProduct,
                    showAddProduct: widget.showAddProduct,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _Surface(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: ProductFilters(searchController: _searchController),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _buildContent(context, listState, canManage),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Resolves the product list into its appropriate display state.
  Widget _buildContent(
    BuildContext context,
    AsyncValue<ProductListState> listState,
    bool canManage,
  ) {
    if (listState.hasError && !listState.hasValue) {
      final AppException failure = mapError(
        listState.error!,
        fallbackMessage: ErrorMessages.loadProducts,
      );

      return _Surface(
        child: ErrorState(
          message: failure.userMessage,
          onRetry: () {
            ref.read(productListProvider.notifier).refresh();
          },
        ),
      );
    }

    if (listState.isLoading && !listState.hasValue) {
      return const _Surface(child: SkeletonRows(rows: 6));
    }

    final ProductListState? state = listState.value;

    if (state == null) {
      return const _Surface(child: SkeletonRows(rows: 4));
    }

    if (state.isEmpty) {
      return _buildEmptyState(state);
    }

    return _buildResults(context, state, canManage);
  }

  /// Handles filtered-empty and catalogue-empty states separately.
  Widget _buildEmptyState(ProductListState state) {
    if (state.isEmptyBecauseOfFilters) {
      return _Surface(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.xl,
        ),
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No products found',
          message:
              'Try a different product name, SKU or barcode, or clear your '
              'filters to see everything.',
          actionLabel: state.filter.hasQuery ? 'Clear search' : 'Clear filters',
          actionIcon: Icons.filter_alt_off_outlined,
          onAction: () {
            _searchController.clear();
            ref.read(productListProvider.notifier).resetAll();
          },
        ),
      );
    }

    return _Surface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xl,
      ),
      child: EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No products yet',
        message:
            'Add your first product to start building your product catalogue.',
        actionLabel: widget.showAddProduct ? 'Add Product' : null,
        actionIcon: Icons.add_rounded,
        onAction: widget.showAddProduct
            ? (widget.onAddProduct ?? _navigateToAddProduct)
            : null,
      ),
    );
  }

  /// Product results: table, grid or stacked cards.
  Widget _buildResults(
    BuildContext context,
    ProductListState state,
    bool canManage,
  ) {
    final List<Product> products = state.products;
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool canSwitch =
                constraints.maxWidth >= AppBreakpoints.tableMinWidth;

            final bool useTable =
                canSwitch && _viewMode == ProductViewMode.table;

            return Row(
              children: <Widget>[
                Expanded(
                  child: _ResultSummary(
                    count: products.length,
                    isSearch: state.filter.hasQuery,
                    isReloading: state.isReloading,
                  ),
                ),
                if (canSwitch) ...<Widget>[
                  const SizedBox(width: AppSpacing.md),
                  ProductViewToggle(
                    mode: useTable
                        ? ProductViewMode.table
                        : ProductViewMode.grid,
                    onChanged: (ProductViewMode mode) {
                      setState(() => _viewMode = mode);
                    },
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide =
                constraints.maxWidth >= AppBreakpoints.tableMinWidth;

            if (wide && _viewMode == ProductViewMode.table) {
              return _Surface(
                padding: EdgeInsets.zero,
                child: ProductTable(
                  products: products,
                  canManage: canManage,
                  onView: widget.onViewProduct ?? _internalOnViewProduct!,
                  onEdit: widget.onEditProduct ?? _internalOnEditProduct!,
                  onToggleActive:
                      widget.onToggleActive ?? _internalOnToggleActive!,
                  onDelete: widget.onDelete ?? _internalOnDelete!,
                ),
              );
            }

            if (constraints.maxWidth >= AppBreakpoints.gridMinWidth) {
              return _Surface(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: ProductGrid(
                  products: products,
                  canManage: canManage,
                  onView: widget.onViewProduct ?? _internalOnViewProduct!,
                  onEdit: widget.onEditProduct ?? _internalOnEditProduct!,
                  onToggleActive:
                      widget.onToggleActive ?? _internalOnToggleActive!,
                  onDelete: widget.onDelete ?? _internalOnDelete!,
                  onAddToCart: widget.showTransaction
                      ? (Product product) {
                          final bool added = ref
                              .read(cartProvider.notifier)
                              .add(
                                product,
                                businessId: ref.read(requireBusinessIdProvider),
                              );
                          if (!added) {
                            AppSnack.error(
                              context,
                              'Cannot add more ${product.name}: stock limit reached.',
                            );
                          }
                        }
                      : null,
                ),
              );
            }

            return Column(
              children: <Widget>[
                for (int i = 0; i < products.length; i++) ...<Widget>[
                  ProductCard(
                    product: products[i],
                    canManage: canManage,
                    onView: () {
                      (widget.onViewProduct ?? _internalOnViewProduct!)(
                        products[i],
                      );
                    },
                    onEdit: () {
                      (widget.onEditProduct ?? _internalOnEditProduct!)(
                        products[i],
                      );
                    },
                    onToggleActive: () {
                      (widget.onToggleActive ?? _internalOnToggleActive!)(
                        products[i],
                      );
                    },
                    onDelete: () {
                      (widget.onDelete ?? _internalOnDelete!)(products[i]);
                    },
                  ),
                  if (i != products.length - 1)
                    const SizedBox(height: AppSpacing.sm),
                ],
              ],
            );
          },
        ),
        if (state.canLoadMore) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: OutlinedButton.icon(
              onPressed: state.isLoadingMore ? null : () => _loadMore(context),
              icon: state.isLoadingMore
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.expand_more_rounded, size: 18),
              label: Text(state.isLoadingMore ? 'Loading...' : 'Load more'),
              style: OutlinedButton.styleFrom(
                backgroundColor: theme.colorScheme.surface,
                side: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
        if (state.filter.hasQuery)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              'Showing the closest matches. Refine your search to narrow the '
              'results.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
                letterSpacing: 0.1,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }

  Future<void> _loadMore(BuildContext context) async {
    try {
      await ref.read(productListProvider.notifier).loadMore();
    } on AppException catch (error) {
      if (!context.mounted) return;
      AppSnack.error(context, error.userMessage);
    }
  }

  /// Navigate to Add Product.
  void _navigateToAddProduct() {
    if (!context.mounted) return;

    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const AddProductPage()),
    );
  }

  /// Navigate to Product Details and refresh on return.
  void _navigateToProductDetails(Product product) {
    if (!context.mounted) return;

    Navigator.of(context)
        .push<Product?>(
          MaterialPageRoute<Product?>(
            builder: (_) => ProductDetailsPage(product: product),
          ),
        )
        .then((_) {
          if (!context.mounted) return;

          ref.read(productListProvider.notifier).refresh();
        });
  }

  /// Navigate to Edit Product and refresh after editing.
  void _navigateToEditProductWithRefresh(Product product) {
    if (!context.mounted) return;

    final VoidCallback onProductUpdated = () {
      if (!context.mounted) return;

      ref.read(productListProvider.notifier).refresh();
    };

    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => EditProductPage(
              product: product,
              onProductUpdated: onProductUpdated,
            ),
          ),
        )
        .then((_) {
          if (!context.mounted) return;

          ref.read(productListProvider.notifier).refresh();
        });
  }

  /// Completes the open sale against Firestore.
  ///
  /// Flow: PAY NOW opens the payment dialog (method + amounts) — the
  /// sale is NEVER completed from the panel tap alone. On confirm,
  /// the sale is re-priced and stock-checked transactionally by
  /// `SaleRepository` from the live product documents — cart snapshot
  /// prices are never trusted, and the captured amount due is
  /// re-validated against the repriced total. The cart is cleared
  /// and the product list refreshed **only after** the transaction
  /// commits; on failure the cart (and payment entry, via the
  /// idempotent sale id) is preserved untouched for a safe retry.
  Future<void> _completeSaleInternal() async {
    if (_isCheckingOut || !mounted) return;

    final String? uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    if (!ref.read(canSellProductsProvider)) {
      AppSnack.error(context, ErrorMessages.noPermission);
      return;
    }

    final List<CartLine> lines = List<CartLine>.unmodifiable(
      ref.read(cartProvider),
    );
    if (lines.isEmpty) return;

    final String businessId = ref.read(requireBusinessIdProvider);
    final String? cartBusinessId = ref.read(cartProvider.notifier).businessId;
    if (cartBusinessId != null && cartBusinessId != businessId) {
      AppSnack.error(
        context,
        'This cart belongs to another business. Please clear it and '
        'start a new sale.',
      );
      return;
    }

    final double totalDue = lines.fold<double>(
      0,
      (double sum, CartLine line) => sum + line.lineTotal,
    );
    final String currency =
        ref.read(currentBusinessProvider).value?.currency ??
        Business.defaultCurrency;

    // Payment capture first: cancelling here changes nothing.
    final SalePayment? payment = await PaymentDialog.show(
      context,
      lines: lines,
      totalDue: totalDue,
      currency: currency,
    );
    if (payment == null || !mounted) return;

    // Fresh id per press; reused only if this same press is retried
    // after a failure with the cart unchanged (idempotent retry).
    _pendingSaleId ??= 'sale-${DateTime.now().microsecondsSinceEpoch}';

    setState(() => _isCheckingOut = true);

    try {
      final Sale sale = await ref
          .read(saleRepositoryProvider)
          .completeSale(
            businessId: businessId,
            soldBy: uid,
            lines: lines
                .map(
                  (CartLine line) =>
                      (productId: line.product.id, quantity: line.quantity),
                )
                .toList(growable: false),
            saleId: _pendingSaleId!,
            payment: payment,
            currency: currency,
          );

      // Committed: now (and only now) clear the cart and refresh stock.
      _pendingSaleId = null;
      ref.read(cartProvider.notifier).clear();
      unawaited(ref.read(productListProvider.notifier).refresh());

      if (!mounted) return;
      await _showSaleReceipt(sale);
    } on AppException catch (error) {
      if (!mounted) return;
      AppSnack.error(context, error.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'ProductsPage.completeSale');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(
          error,
          fallbackMessage: 'We could not complete this sale. Please try again.',
        ).userMessage,
      );
    } finally {
      if (mounted) setState(() => _isCheckingOut = false);
    }
  }

  /// Post-commit receipt: sale id, method, recorded amount and change
  /// (cash) / confirmation code (M-PESA). Shown only after the
  /// transaction committed, so it can never promise a sale that did
  /// not persist.
  Future<void> _showSaleReceipt(Sale sale) async {
    final SalePayment payment = sale.payment;
    final bool isCash = payment.method == PaymentMethod.cash;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Sale completed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _ReceiptRow(label: 'Sale ID', value: sale.id),
            _ReceiptRow(label: 'Payment method', value: payment.method.label),
            _ReceiptRow(
              label: isCash ? 'Amount paid' : 'Amount recorded',
              value: CurrencyFormatter.format(sale.total),
            ),
            if (isCash) ...<Widget>[
              _ReceiptRow(
                label: 'Cash received',
                value: CurrencyFormatter.format(payment.amountReceived),
              ),
              _ReceiptRow(
                label: 'Change given',
                value: CurrencyFormatter.format(payment.changeGiven),
              ),
            ] else
              _ReceiptRow(
                label: 'M-PESA code',
                value: payment.mpesaTransactionCode ?? '—',
              ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(
                  dialogContext,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isCash
                    ? 'Change: ${CurrencyFormatter.format(payment.changeGiven)}'
                    : 'M-PESA payment recorded (unverified) — '
                          'code ${payment.mpesaTransactionCode} kept for reconciliation.',
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  /// Toggle a product's active status in Firestore.
  Future<void> _toggleProductActiveInternal(Product product) async {
    if (!context.mounted) return;

    final String businessId = ref.read(requireBusinessIdProvider);
    final String? uid = ref.read(currentUserIdProvider);

    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }

    try {
      await ref
          .read(productReaderProvider)
          .toggleProductActive(
            businessId: businessId,
            productId: product.id,
            updatedBy: uid,
          );

      if (!mounted) return;

      ref.read(productListProvider.notifier).refresh();

      AppSnack.success(context, 'Product status updated successfully');
    } on AppException catch (error) {
      if (!mounted) return;

      AppSnack.error(context, error.userMessage);
    } catch (_) {
      if (!mounted) return;

      AppSnack.error(context, 'Failed to update product status');
    }
  }

  /// Confirmed soft-delete: the rules deny hard deletes, so deletion
  /// deactivates the product (it leaves the storefront/POS and stays
  /// visible to managers under Inactive).
  Future<void> _deleteProductInternal(Product product) async {
    if (!mounted) return;
    if (!ref.read(canManageProductsProvider)) {
      AppSnack.error(context, ErrorMessages.noPermission);
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete product?'),
        content: Text(
          'Delete "${product.name}"? It will be deactivated and removed '
          'from sale. The record is kept for reporting and can be '
          'reactivated from the Inactive filter.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final String businessId = ref.read(requireBusinessIdProvider);
    final String? uid = ref.read(currentUserIdProvider);

    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }

    try {
      await ref
          .read(productWriterProvider)
          .deleteProduct(
            businessId: businessId,
            productId: product.id,
            updatedBy: uid,
          );

      if (!mounted) return;

      ref.read(productListProvider.notifier).refresh();
      AppSnack.success(context, 'Product deleted');
    } on AppException catch (error) {
      if (!mounted) return;
      AppSnack.error(context, error.userMessage);
    } catch (_) {
      if (!mounted) return;
      AppSnack.error(context, 'Failed to delete product');
    }
  }
}

/// Page-specific heading.
/// Global branding and navigation are provided by AppShell.
class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.onAddProduct, required this.showAddProduct});

  final VoidCallback? onAddProduct;
  final bool showAddProduct;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool narrow =
            constraints.maxWidth < AppBreakpoints.headerStackWidth;

        final Widget title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Products',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.35,
                color: theme.colorScheme.onSurface,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Manage your inventory and product information',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
        );

        final Widget addButton = FilledButton.icon(
          onPressed: onAddProduct,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Product'),
          style: FilledButton.styleFrom(
            elevation: 0,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 12,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        );

        if (!showAddProduct) return title;

        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              title,
              const SizedBox(height: AppSpacing.md),
              Align(alignment: Alignment.centerLeft, child: addButton),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(child: title),
            const SizedBox(width: AppSpacing.md),
            addButton,
          ],
        );
      },
    );
  }
}

/// Consistent elevated surface with subtle hairline border and soft radius.
class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.md,
    ),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    const BorderRadius radius = BorderRadius.all(Radius.circular(16));

    return Material(
      color: theme.colorScheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Product result count pill and subtle loading indicator.
class _ResultSummary extends StatelessWidget {
  const _ResultSummary({
    required this.count,
    required this.isSearch,
    required this.isReloading,
  });

  final int count;
  final bool isSearch;
  final bool isReloading;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    final String noun = switch ((isSearch, count)) {
      (true, 1) => 'match',
      (true, _) => 'matches',
      (false, 1) => 'product',
      (false, _) => 'products',
    };

    return Row(
      children: <Widget>[
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.55,
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    '$count $noun',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                      height: 1.2,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    isSearch ? ' · filtered results' : ' · showing all',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isReloading) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ],
    );
  }
}

/// One label/value line on the sale receipt dialog.
class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}