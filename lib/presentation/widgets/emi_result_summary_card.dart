import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/emi_calculation_model.dart';
import '../providers/format_provider.dart';
import '../theme/app_theme.dart';

/// Summary tab of the EMI calculator: verdict, money split, order summary,
/// hidden fees and the bank rule note. The monthly EMI itself is pinned at the
/// top of the screen.
class EmiResultSummaryCard extends ConsumerWidget {
  final EmiResult result;

  const EmiResultSummaryCard({super.key, required this.result});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fmt = ref.watch(formatHelperProvider);
    final status = context.status;
    final extra = result.netAdditionalCost;
    final costsMore = extra > 1;

    final principal = result.netPrincipal;
    final interest = result.totalActualInterest;
    final taxes = result.totalHiddenCharges;
    final flex = (double v) => (v * 100).round().clamp(1, 1 << 30);

    Widget card({required Widget child, Color? color, Color? border}) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: color ?? cs.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
            border: border == null ? null : Border.all(color: border),
          ),
          child: child,
        );

    Widget title(IconData i, String t, {Color? iconColor, Widget? trailing}) => Row(
          children: [
            Icon(i, size: 18, color: iconColor ?? cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(t, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
            if (trailing != null) trailing,
          ],
        );

    Widget legend(Color c, String label, double v) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Flexible(child: Text(label, style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant))),
              ]),
              Text(fmt.formatCurrency(v),
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        );

    final verdictColor = costsMore ? status.warning : status.success;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Verdict
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: verdictColor.withAlpha(36),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            Icon(costsMore ? Icons.bolt : Icons.check_circle_outline, color: verdictColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    costsMore
                        ? 'This purchase costs you more than the sticker price'
                        : 'No extra cost over the sticker price',
                    style: theme.textTheme.bodySmall?.copyWith(color: verdictColor),
                  ),
                  Text(
                    costsMore ? '+${fmt.formatCurrency(extra)}' : fmt.formatCurrency(0),
                    style: theme.textTheme.titleLarge
                        ?.copyWith(color: verdictColor, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ]),
        ),

        // Where the money goes
        card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(Icons.insights, 'Where your money goes'),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 10,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(flex: flex(principal), child: ColoredBox(color: cs.primary)),
                    if (interest > 0) ...[
                      const SizedBox(width: 2),
                      Expanded(flex: flex(interest), child: ColoredBox(color: status.warning)),
                    ],
                    if (taxes > 0) ...[
                      const SizedBox(width: 2),
                      Expanded(flex: flex(taxes), child: ColoredBox(color: cs.error)),
                    ],
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                legend(cs.primary, 'Principal', principal),
                legend(status.warning, 'Interest', interest),
                legend(cs.error, 'GST & fees', taxes),
              ]),
            ],
          ),
        ),

        // Order summary
        card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(Icons.receipt_long_outlined, 'Order summary'),
              const SizedBox(height: 8),
              _row(context, 'Product total', fmt.formatCurrency(result.originalAmount)),
              if (result.instantBankDiscount > 0)
                _row(context, 'Instant bank discount', '−${fmt.formatCurrency(result.instantBankDiscount)}',
                    color: status.success),
              if (result.isNoCostEmi && result.noCostDiscount > 0)
                _row(context, 'No-cost EMI discount', '−${fmt.formatCurrency(result.noCostDiscount)}',
                    color: status.success),
              Divider(height: 18, color: cs.outlineVariant),
              _row(context, 'Order total (loan principal)', fmt.formatCurrency(result.netPrincipal), bold: true),
              _row(context, 'Interest (charged by bank)', fmt.formatCurrency(result.totalStandardInterest)),
              Divider(height: 18, color: cs.outlineVariant),
              _row(context, 'Total cost (payable to bank)', fmt.formatCurrency(result.totalPayableToBank), bold: true),
            ],
          ),
        ),

        // True cost
        card(
          color: status.warning.withAlpha(20),
          border: status.warning.withAlpha(80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title(
                result.isNoCostEmi ? Icons.shield_outlined : Icons.sell_outlined,
                result.isNoCostEmi ? 'True cost & hidden fees' : 'Taxes & bank charges',
                iconColor: status.warning,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: status.warning.withAlpha(50),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('ACTUAL OUTFLOW',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: status.warning, fontWeight: FontWeight.w700, fontSize: 10)),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                result.isNoCostEmi
                    ? 'While interest is discounted upfront by the merchant, government regulations and banks charge GST & processing fees:'
                    : 'Applicable GST and bank charges on this transaction:',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              if (result.isCreditCard)
                _row(context, '18% GST on interest', fmt.formatCurrency(result.totalGstOnInterest), color: cs.error),
              if (result.processingFee > 0) ...[
                _row(context, 'Bank processing fee', fmt.formatCurrency(result.processingFee), color: cs.error),
                if (result.isCreditCard && result.gstOnProcessingFee > 0)
                  _row(context, '18% GST on processing fee', fmt.formatCurrency(result.gstOnProcessingFee),
                      color: cs.error),
              ],
              Divider(height: 18, color: cs.outlineVariant),
              _row(context, 'Total non-waived charges', fmt.formatCurrency(result.totalHiddenCharges),
                  bold: true, color: cs.error),
              const SizedBox(height: 4),
              _row(context, 'Total out-of-pocket expense', fmt.formatCurrency(result.totalOutOfPocketCost),
                  bold: true, color: cs.primary, large: true),
            ],
          ),
        ),

        // Rule note
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.secondaryContainer.withAlpha(120),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.info_outline, size: 18, color: cs.onSecondaryContainer),
                const SizedBox(width: 8),
                Text('Bank calculation rule',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600, color: cs.onSecondaryContainer)),
              ]),
              const SizedBox(height: 6),
              Text(
                '• The 1st EMI interest is prorated on ${result.firstCycleDays} days between booking and the first payment due date.\n'
                '• Later EMIs follow standard 30-day billing.\n'
                '• 18% GST is billed monthly on the interest part of each EMI.\n'
                '• The one-time processing fee is charged in your 1st statement.',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSecondaryContainer, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, String label, String value,
      {bool bold = false, bool large = false, Color? color}) {
    final theme = Theme.of(context);
    final base = large ? theme.textTheme.titleMedium : theme.textTheme.bodyMedium;
    final style = base?.copyWith(
      fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
      color: color ?? (bold ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Text(value,
              style: style?.copyWith(
                  color: color ?? theme.colorScheme.onSurface,
                  fontWeight: bold || large ? FontWeight.w600 : FontWeight.w500)),
        ],
      ),
    );
  }
}
