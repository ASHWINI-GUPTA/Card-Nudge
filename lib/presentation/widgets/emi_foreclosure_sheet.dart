import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/emi_calculation_model.dart';
import '../../helper/emi_calculator.dart';
import '../providers/format_provider.dart';
import '../theme/app_theme.dart';

/// Foreclose tab: drag the closure date, compare keep paying vs close now.
class EmiForeclosureCard extends ConsumerStatefulWidget {
  final EmiResult emiResult;
  final DateTime bookingDate;

  const EmiForeclosureCard({
    super.key,
    required this.emiResult,
    required this.bookingDate,
  });

  @override
  ConsumerState<EmiForeclosureCard> createState() => _EmiForeclosureCardState();
}

class _EmiForeclosureCardState extends ConsumerState<EmiForeclosureCard> {
  late int _offset; // days after booking

  DateTime get _start =>
      DateTime(widget.bookingDate.year, widget.bookingDate.month, widget.bookingDate.day);

  DateTime get _end {
    final s = widget.emiResult.schedule;
    return s.isNotEmpty
        ? s.last.dueDate.add(const Duration(days: 30))
        : _start.add(const Duration(days: 365));
  }

  int get _span => _end.difference(_start).inDays.clamp(1, 100000);

  @override
  void initState() {
    super.initState();
    final s = widget.emiResult.schedule;
    final d = s.isNotEmpty
        ? s.first.dueDate.add(const Duration(days: 5)).difference(_start).inDays
        : 35;
    _offset = d.clamp(0, _span);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fmt = ref.watch(formatHelperProvider);
    final status = context.status;
    final span = _span;
    final offset = _offset.clamp(0, span);
    final date = _start.add(Duration(days: offset));

    final f = EmiCalculator.calculateForeclosure(
      emiResult: widget.emiResult,
      foreclosureDate: date,
      bookingDate: widget.bookingDate,
    );
    final rest = widget.emiResult.schedule
        .where((e) => e.dueDate.isAfter(date))
        .fold<double>(0, (a, e) => a + e.emiAmount);
    final save = rest - f.totalPayableToClose;
    final saves = save > 1;
    final vColor = saves ? status.success : status.warning;

    Widget card(Widget child) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: cs.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: child,
        );

    Widget row(String l, String v, {bool bold = false, Color? color, bool large = false}) {
      final base = large ? theme.textTheme.titleMedium : theme.textTheme.bodyMedium;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(l,
                  style: base?.copyWith(
                      color: bold ? cs.onSurface : (color ?? cs.onSurfaceVariant),
                      fontWeight: bold ? FontWeight.w600 : FontWeight.w400)),
            ),
            const SizedBox(width: 12),
            Text(v,
                style: base?.copyWith(
                    color: color ?? cs.onSurface,
                    fontWeight: bold ? FontWeight.w600 : FontWeight.w500)),
          ],
        ),
      );
    }

    Widget compare(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                Text(value, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.lock_clock, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text('Foreclosure simulator',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 4),
            Text(
              'Early-closure charges as per SBI Card / bank merchant-EMI rules: 3% fee + GST + pro-rata daily interest adjustment.',
              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Closure request date',
                        style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                    Text(fmt.formatDate(date, format: 'd MMM yyyy'),
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  f.afterEmiNumber > 0 ? 'After EMI ${f.afterEmiNumber}' : 'Before EMI 1',
                  style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.onPrimaryContainer, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
            Slider(
              min: 0,
              max: span.toDouble(),
              divisions: span,
              value: offset.toDouble(),
              onChanged: (v) => setState(() => _offset = v.round()),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(fmt.formatDate(_start, format: 'd MMM'),
                    style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                Text(fmt.formatDate(_end, format: 'd MMM'),
                    style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
          ],
        )),
        Row(children: [
          compare('Keep paying EMIs', fmt.formatCurrency(rest)),
          const SizedBox(width: 10),
          compare('Close now', fmt.formatCurrency(f.totalPayableToClose)),
        ]),
        const SizedBox(height: 12),
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: vColor.withAlpha(36),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            Icon(saves ? Icons.check_circle_outline : Icons.bolt, color: vColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(saves ? 'Closing now saves you' : 'Closing now costs you more',
                      style: theme.textTheme.bodySmall?.copyWith(color: vColor)),
                  Text(fmt.formatCurrency(save.abs()),
                      style: theme.textTheme.titleLarge
                          ?.copyWith(color: vColor, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ]),
        ),
        card(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.lock_outline, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text('Settlement breakdown',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 8),
            row('Outstanding principal', fmt.formatCurrency(f.outstandingPrincipal)),
            row('Foreclosure fee (${f.foreclosureFeeRate.toStringAsFixed(0)}%)',
                fmt.formatCurrency(f.foreclosureFee)),
            row('18% GST on foreclosure fee', fmt.formatCurrency(f.gstOnForeclosureFee)),
            row(
              f.isInterestDebit ? 'Pro-rata interest (debit)' : 'Pro-rata interest (credit)',
              '${f.isInterestDebit ? '+' : '−'}${fmt.formatCurrency(f.interestAdjustment)}',
              color: f.isInterestDebit ? cs.error : status.success,
            ),
            Divider(height: 18, color: cs.outlineVariant),
            row('Total settlement amount', fmt.formatCurrency(f.totalPayableToClose),
                bold: true, color: cs.primary, large: true),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                f.calculationNotes,
                style: theme.textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        )),
      ],
    );
  }
}
