import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../data/models/emi_calculation_model.dart';
import '../theme/app_theme.dart';
import '../providers/bank_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/emi_calculator_provider.dart';
import '../providers/format_provider.dart';
import '../widgets/credit_card_face.dart' show BankLogo;
import '../widgets/emi_amortization_table.dart';
import '../widgets/emi_foreclosure_sheet.dart';
import '../widgets/emi_result_summary_card.dart';

const _presetTenures = [3, 6, 9, 12, 18, 24];

String _ordinal(int d) {
  if (d >= 11 && d <= 13) return '${d}th';
  switch (d % 10) {
    case 1:
      return '${d}st';
    case 2:
      return '${d}nd';
    case 3:
      return '${d}rd';
    default:
      return '${d}th';
  }
}

class EmiCalculatorScreen extends ConsumerStatefulWidget {
  final String? initialCardId;

  const EmiCalculatorScreen({super.key, this.initialCardId});

  @override
  ConsumerState<EmiCalculatorScreen> createState() =>
      _EmiCalculatorScreenState();
}

class _EmiCalculatorScreenState extends ConsumerState<EmiCalculatorScreen> {
  int _tab = 0;
  bool _customTenure = false;
  late final TextEditingController _amount;
  late final TextEditingController _discount;
  late final TextEditingController _rate;
  late final TextEditingController _fee;
  late final TextEditingController _customMonths;

  @override
  void initState() {
    super.initState();
    final s = ref.read(emiCalculatorProvider);
    String n(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
    _amount = TextEditingController(text: s.productAmount > 0 ? n(s.productAmount) : '');
    _discount = TextEditingController(text: s.instantBankDiscount > 0 ? n(s.instantBankDiscount) : '');
    _rate = TextEditingController(text: n(s.annualInterestRate));
    _fee = TextEditingController(text: s.processingFee > 0 ? n(s.processingFee) : '');
    _customMonths = TextEditingController(text: '15');
    if (widget.initialCardId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(emiCalculatorProvider.notifier).selectCard(widget.initialCardId);
      });
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _discount.dispose();
    _rate.dispose();
    _fee.dispose();
    _customMonths.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, {String? prefix, String? suffix, String? hint}) {
    final cs = Theme.of(context).colorScheme;
    OutlineInputBorder b(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: c),
        );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix == null ? null : '$prefix ',
      suffixText: suffix,
      filled: true,
      fillColor: cs.surfaceContainer,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: b(cs.outlineVariant),
      enabledBorder: b(cs.outlineVariant),
      focusedBorder: b(cs.primary),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final st = ref.watch(emiCalculatorProvider);
    final notifier = ref.read(emiCalculatorProvider.notifier);
    final cards = (ref.watch(creditCardProvider).valueOrNull ?? const <CreditCardModel>[])
        .where((c) => !c.isArchived)
        .toList();
    final banks = ref.watch(bankProvider).valueOrNull ?? const [];
    final fmt = ref.watch(formatHelperProvider);
    final symbol = fmt.formatCurrency(0, decimalDigits: 0).replaceAll('0', '').trim();
    final inputs = [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))];
    final result = st.result;
    final selected = cards.where((c) => c.id == st.selectedCardId).firstOrNull;
    final isCustomValue = _customTenure || !_presetTenures.contains(st.tenureMonths);

    Widget header(IconData i, String t) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
          child: Row(children: [
            Icon(i, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            Text(t, style: theme.textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        );

    return Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('EMI calculator')),
      body: Column(
        children: [
          if (result != null) _EmiHeader(result: result),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              children: [
                header(Icons.credit_card, 'Card for statement & due dates'),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final c in cards)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            avatar: BankLogo(
                              bank: banks.where((b) => b.id == c.bankId).firstOrNull,
                              size: 24,
                              radius: 7,
                            ),
                            label: Text('${c.name} ••${c.last4Digits}'),
                            selected: st.selectedCardId == c.id,
                            showCheckmark: false,
                            onSelected: (_) => notifier.selectCard(c.id),
                          ),
                        ),
                      ChoiceChip(
                        label: const Text('Custom card'),
                        selected: st.selectedCardId == null,
                        showCheckmark: false,
                        onSelected: (_) => notifier.selectCard(null),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (selected != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: cs.primary.withAlpha(30),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      Icon(Icons.event, size: 16, color: cs.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Statement date: ${_ordinal(selected.billingDate.day)} of the month · Grace period: ${selected.dueGracePeriodDays} days',
                          style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600, color: cs.primary),
                        ),
                      ),
                    ]),
                  )
                else
                  Row(children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: st.customBillingStatementDay.toString(),
                        keyboardType: TextInputType.number,
                        decoration: _dec('Billing day (1–28)'),
                        onChanged: (v) {
                          final d = int.tryParse(v);
                          if (d != null && d >= 1 && d <= 28) notifier.updateBillingStatementDay(d);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        initialValue: st.customGracePeriodDays.toString(),
                        keyboardType: TextInputType.number,
                        decoration: _dec('Grace days'),
                        onChanged: (v) {
                          final d = int.tryParse(v);
                          if (d != null && d > 0) notifier.updateGracePeriod(d);
                        },
                      ),
                    ),
                  ]),
                header(Icons.sell_outlined, 'Purchase details'),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: inputs,
                  decoration: _dec('Product / purchase amount', prefix: symbol),
                  onChanged: (v) => notifier.updateProductAmount(double.tryParse(v) ?? 0),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _discount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: inputs,
                  decoration: _dec('Instant bank discount (optional)', prefix: symbol, hint: 'e.g. 5000'),
                  onChanged: (v) => notifier.updateInstantDiscount(double.tryParse(v) ?? 0),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _rate,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: inputs,
                      decoration: _dec('Bank interest (% p.a.)', suffix: '%'),
                      onChanged: (v) => notifier.updateInterestRate(double.tryParse(v) ?? 0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: st.bookingDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) notifier.updateBookingDate(picked);
                      },
                      child: InputDecorator(
                        decoration: _dec('Booking date').copyWith(
                          suffixIcon: const Icon(Icons.calendar_today, size: 18),
                        ),
                        child: Text(
                          fmt.formatDate(st.bookingDate, format: 'dd MMM yyyy'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
                  child: Text('Tenure',
                      style: theme.textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in _presetTenures)
                      ChoiceChip(
                        label: Text('$t mo'),
                        selected: !isCustomValue && st.tenureMonths == t,
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _customTenure = false);
                          notifier.updateTenure(t);
                        },
                      ),
                    ChoiceChip(
                      avatar: const Icon(Icons.edit, size: 16),
                      label: const Text('Custom'),
                      selected: isCustomValue,
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _customTenure = true);
                        notifier.updateTenure(int.tryParse(_customMonths.text) ?? 15);
                      },
                    ),
                  ],
                ),
                if (isCustomValue) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _customMonths,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _dec('Custom tenure (months, 1–60)'),
                    onChanged: (v) {
                      final m = int.tryParse(v);
                      if (m != null && m >= 1) notifier.updateTenure(m);
                    },
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _fee,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: inputs,
                  decoration: _dec('Bank processing fee', prefix: symbol, hint: 'e.g. 199'),
                  onChanged: (v) => notifier.updateProcessingFee(double.tryParse(v) ?? 0),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('No-cost EMI', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text('Merchant gives an upfront discount equal to the bank interest'),
                      value: st.isNoCostEmi,
                      onChanged: notifier.toggleNoCostEmi,
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Credit card transaction', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text('Adds 18% GST on interest and processing fee'),
                      value: st.isCreditCard,
                      onChanged: notifier.toggleCreditCard,
                    ),
                  ]),
                ),
                if (result != null) ...[
                  const SizedBox(height: 22),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, icon: Icon(Icons.insights, size: 18), label: Text('Summary')),
                      ButtonSegment(value: 1, icon: Icon(Icons.calendar_month, size: 18), label: Text('Schedule')),
                      ButtonSegment(value: 2, icon: Icon(Icons.lock_clock, size: 18), label: Text('Foreclose')),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                  const SizedBox(height: 14),
                  if (_tab == 0)
                    EmiResultSummaryCard(result: result)
                  else if (_tab == 1)
                    EmiAmortizationTable(schedule: result.schedule, isCreditCard: result.isCreditCard)
                  else
                    EmiForeclosureCard(emiResult: result, bookingDate: st.bookingDate),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pinned monthly EMI, always visible while inputs are edited.
class _EmiHeader extends ConsumerWidget {
  const _EmiHeader({required this.result});
  final EmiResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fmt = ref.watch(formatHelperProvider);
    final r = result;
    final showFirst = r.firstCycleDays != 30 && r.adjustedFirstEmi != r.standardMonthlyEmi;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      color: theme.scaffoldBackgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(r.isNoCostEmi ? 'Monthly no-cost EMI' : 'Monthly EMI',
                style: theme.textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
            if (r.isNoCostEmi) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: context.status.successContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('No-cost',
                    style: theme.textTheme.labelSmall?.copyWith(
                        color: context.status.onSuccessContainer, fontWeight: FontWeight.w600)),
              ),
            ],
          ]),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(fmt.formatCurrency(r.standardMonthlyEmi),
                  style: theme.textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w500)),
              const SizedBox(width: 6),
              Text('× ${r.tenureMonths}m',
                  style: theme.textTheme.titleMedium?.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
          if (showFirst)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.primary.withAlpha(30),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '1st EMI ${fmt.formatCurrency(r.adjustedFirstEmi)} · ${r.firstCycleDays} days to 1st due date',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w600, color: cs.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
