import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/emi_calculation_model.dart';
import '../providers/format_provider.dart';
import '../theme/app_theme.dart';

/// Schedule tab: one card per month with a principal / interest / GST bar.
class EmiAmortizationTable extends ConsumerWidget {
  final List<AmortizationEntry> schedule;
  final bool isCreditCard;

  const EmiAmortizationTable({
    super.key,
    required this.schedule,
    required this.isCreditCard,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fmt = ref.watch(formatHelperProvider);
    final warn = context.status.warning;
    int flex(double v) => (v * 100).round().clamp(1, 1 << 30);

    Widget key(Color c, String t) => Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(t, style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        );

    final small = theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            'MRA (monthly repayment amount) excludes taxes. Taxes reflect 18% GST billed in the statement.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant, fontStyle: FontStyle.italic),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(children: [
            key(cs.primary, 'Principal'),
            key(warn, 'Interest'),
            if (isCreditCard) key(cs.error, 'GST'),
          ]),
        ),
        Container(
          decoration: BoxDecoration(
            color: cs.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final e in schedule) ...[
                if (e.monthNumber > 1) Divider(height: 1, color: cs.outlineVariant),
                Container(
                  color: e.monthNumber == 1 && e.daysInCycle != 30
                      ? cs.primary.withAlpha(20)
                      : null,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: cs.surfaceContainerHighest,
                          child: Text('${e.monthNumber}', style: theme.textTheme.labelMedium),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${fmt.formatDate(e.billingDate, format: 'd MMM')} statement',
                                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                              Text('due ${fmt.formatDate(e.dueDate, format: 'd MMM yyyy')}', style: small),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(fmt.formatCurrency(e.emiAmount),
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                            Text('EMI', style: small),
                          ],
                        ),
                      ]),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          height: 5,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(flex: flex(e.principalAmount), child: ColoredBox(color: cs.primary)),
                            const SizedBox(width: 1),
                            Expanded(flex: flex(e.interestAmount), child: ColoredBox(color: warn)),
                            if (isCreditCard) ...[
                              const SizedBox(width: 1),
                              Expanded(flex: flex(e.gstTax), child: ColoredBox(color: cs.error)),
                            ],
                          ]),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 2,
                        children: [
                          Text('Principal ${fmt.formatCurrency(e.principalAmount)}', style: small),
                          Text('Interest ${fmt.formatCurrency(e.interestAmount)}',
                              style: small?.copyWith(color: warn)),
                          if (isCreditCard)
                            Text('GST ${fmt.formatCurrency(e.gstTax)}', style: small?.copyWith(color: cs.error)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Balance after', style: small),
                          Text(fmt.formatCurrency(e.balancePrincipal), style: small),
                        ],
                      ),
                      if (e.monthNumber == 1 && e.daysInCycle != 30)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(children: [
                            Icon(Icons.schedule, size: 13, color: cs.primary),
                            const SizedBox(width: 6),
                            Text('Adjusted for ${e.daysInCycle} days',
                                style: small?.copyWith(color: cs.primary, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
