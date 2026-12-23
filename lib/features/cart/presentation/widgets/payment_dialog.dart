import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../sales/data/sale_models.dart';
import '../../providers/cart_provider.dart';

/// Payment capture for one checkout.
///
/// Shown when PAY NOW is pressed (it never completes a sale by
/// itself): the cashier picks M-PESA or Cash, fills the method's
/// fields, and confirms. The returned [SalePayment] is handed to the
/// transactional checkout, which re-validates the amount due against
/// freshly read Firestore prices.
///
/// * M-PESA: amount due (read-only) + confirmation/message code
///   (trimmed, uppercased, 5-32 letters/digits). Recorded as
///   `recorded` - manually referenced, never auto-verified; no PIN,
///   no STK push.
/// * Cash: amount received + live change (`received - due`). The
///   sale revenue is the amount due, never the cash handed over.
///
/// Values are preserved in the controllers while the dialog is open,
/// so a validation error never loses typed input. Double-submits are
/// impossible: confirm pops exactly once and disables while busy.
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({
    super.key,
    required this.lines,
    required this.totalDue,
    this.currency,
    this.isSubmitting = false,
  });

  /// Immutable snapshot of the cart at PAY NOW time.
  final List<CartLine> lines;

  /// Cart total the payment must cover.
  final double totalDue;

  /// ISO code for display (defaults to KES formatting).
  final String? currency;

  /// True while the Firestore transaction runs: disables Confirm.
  final bool isSubmitting;

  /// Shows the dialog and resolves with the captured payment, or
  /// `null` if cancelled.
  static Future<SalePayment?> show(
    BuildContext context, {
    required List<CartLine> lines,
    required double totalDue,
    String? currency,
  }) {
    return showDialog<SalePayment>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) =>
          PaymentDialog(lines: lines, totalDue: totalDue, currency: currency),
    );
  }

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _mpesaCodeController = TextEditingController();
  final TextEditingController _cashReceivedController = TextEditingController();

  PaymentMethod _method = PaymentMethod.cash;
  bool _submitted = false;

  @override
  void dispose() {
    _mpesaCodeController.dispose();
    _cashReceivedController.dispose();
    super.dispose();
  }

  double? get _cashReceived =>
      double.tryParse(_cashReceivedController.text.trim());

  double? get _change {
    final double? received = _cashReceived;
    if (received == null) return null;
    return received - widget.totalDue;
  }

  bool get _busy => widget.isSubmitting || _submitted;

  void _confirm() {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final SalePayment payment = switch (_method) {
      PaymentMethod.cash => SalePayment.cash(
        amountDue: widget.totalDue,
        amountReceived: _cashReceived!,
      ),
      PaymentMethod.mpesa => SalePayment.mpesa(
        amountDue: widget.totalDue,
        rawCode: _mpesaCodeController.text,
      ),
    };

    setState(() => _submitted = true);
    Navigator.of(context).pop(payment);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return AlertDialog(
      title: const Text('Complete payment'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _OrderSummary(lines: widget.lines, totalDue: widget.totalDue),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _MethodTile(
                        icon: Icons.payments_outlined,
                        label: 'Cash',
                        selected: _method == PaymentMethod.cash,
                        enabled: !_busy,
                        onTap: () =>
                            setState(() => _method = PaymentMethod.cash),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MethodTile(
                        icon: Icons.phone_android_rounded,
                        label: 'M-PESA',
                        selected: _method == PaymentMethod.mpesa,
                        enabled: !_busy,
                        onTap: () =>
                            setState(() => _method = PaymentMethod.mpesa),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_method == PaymentMethod.cash)
                  _CashFields(
                    receivedController: _cashReceivedController,
                    totalDue: widget.totalDue,
                    change: _change,
                    enabled: !_busy,
                    onChanged: (_) => setState(() {}),
                  )
                else
                  _MpesaFields(
                    codeController: _mpesaCodeController,
                    totalDue: widget.totalDue,
                    enabled: !_busy,
                  ),
                const SizedBox(height: 8),
                Text(
                  _method == PaymentMethod.cash
                      ? 'Cash received is recorded separately from the sale amount.'
                      : 'Recorded from the customer confirmation code - verify manually.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _confirm,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(_busy ? 'Completing sale…' : 'Confirm payment'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.brandMint,
            foregroundColor: AppColors.brandTealDeep,
          ),
        ),
      ],
    );
  }
}

/// Compact order summary: one row per line plus the payable total.
class _OrderSummary extends StatelessWidget {
  const _OrderSummary({required this.lines, required this.totalDue});

  final List<CartLine> lines;
  final double totalDue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final CartLine line in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${line.quantity} x ${line.product.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  CurrencyFormatter.format(line.lineTotal),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        const Divider(height: 16),
        Row(
          children: <Widget>[
            Text(
              'Amount due',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              CurrencyFormatter.format(totalDue),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.brandTeal,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// M-PESA / Cash selector tile.
class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color border = selected ? AppColors.brandTeal : scheme.outlineVariant;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.55)
          : scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: selected ? 2 : 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 26, color: scheme.onSurface),
              const SizedBox(height: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (selected)
                Text(
                  'Selected',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.brandTeal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cash fields: amount received + live change.
class _CashFields extends StatelessWidget {
  const _CashFields({
    required this.receivedController,
    required this.totalDue,
    required this.change,
    required this.enabled,
    required this.onChanged,
  });

  final TextEditingController receivedController;
  final double totalDue;
  final double? change;
  final bool enabled;
  final ValueChanged<String> onChanged;

  String? _validateReceived(String? value) {
    final double? parsed = double.tryParse((value ?? '').trim());
    if (parsed == null) return 'Enter the amount received';
    if (parsed <= 0) return 'Amount received must be greater than zero';
    if (parsed < totalDue) {
      return 'Amount received is less than the amount due (${CurrencyFormatter.format(totalDue)})';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double? changeValue = change;
    final bool short = changeValue != null && changeValue < 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          key: const ValueKey('cash-amount-received'),
          controller: receivedController,
          enabled: enabled,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Amount received',
            hintText: '0.00',
            prefixIcon: Icon(Icons.paid_outlined),
            border: OutlineInputBorder(),
          ),
          validator: _validateReceived,
          onChanged: onChanged,
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Text(
              'Change to give',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              changeValue == null
                  ? '—'
                  : CurrencyFormatter.format(changeValue < 0 ? 0 : changeValue),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: short ? theme.colorScheme.error : AppColors.brandTeal,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        if (short)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Short by ${CurrencyFormatter.format(-changeValue)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}

/// M-PESA fields: read-only amount due + confirmation code.
class _MpesaFields extends StatelessWidget {
  const _MpesaFields({
    required this.codeController,
    required this.totalDue,
    required this.enabled,
  });

  final TextEditingController codeController;
  final double totalDue;
  final bool enabled;

  String? _validateCode(String? value) {
    final String code = SalePayment.normalizeMpesaCode(value ?? '');
    if (code.isEmpty) return 'Enter the M-PESA confirmation code';
    if (!SalePayment.isValidMpesaCode(code)) {
      return 'Code must be ${SalePayment.minMpesaCodeLength}-${SalePayment.maxMpesaCodeLength} letters/digits';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          enabled: false,
          initialValue: CurrencyFormatter.format(totalDue),
          decoration: const InputDecoration(
            labelText: 'Amount due',
            prefixIcon: Icon(Icons.lock_outline_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey('mpesa-confirmation-code'),
          controller: codeController,
          enabled: enabled,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'M-PESA confirmation code',
            hintText: 'e.g. QK7X2ABC123',
            helperText: 'From the customer M-PESA message. Stored as entered (uppercased) for manual verification.',
            prefixIcon: Icon(Icons.sms_outlined),
            border: OutlineInputBorder(),
          ),
          validator: _validateCode,
        ),
      ],
    );
  }
}
