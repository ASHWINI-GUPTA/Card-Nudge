import 'package:flutter/material.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/hive/models/credit_card_model.dart';
import '../../../data/hive/models/detected_message_model.dart';
import '../../../data/hive/storage/payment_storage.dart';
import '../../../services/bill_detection/bill_matcher.dart';
import '../../../services/bill_detection/bill_reader.dart';
import '../../providers/bill_detection_provider.dart';
import '../../providers/credit_card_provider.dart';
import '../../providers/format_provider.dart';
import 'bill_detection_ui.dart';

/// Review a detected bill or payment. Anything missing or wrong is fixed by
/// tapping another value found in the message, typing it, or picking a date.
class BillReviewSheet extends ConsumerStatefulWidget {
  final DetectedMessageModel message;
  const BillReviewSheet({super.key, required this.message});

  /// Opens the sheet; shows the result (with Undo) in the caller's scaffold.
  static Future<void> show(BuildContext context, DetectedMessageModel msg) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => BillReviewSheet(message: msg),
    );
  }

  /// Confirms [msg] as it stands and reports the result with Undo.
  static Future<void> confirm(
    WidgetRef ref,
    ScaffoldMessengerState messenger,
    DetectedMessageModel msg,
  ) async {
    final notifier = ref.read(billDetectionProvider.notifier);
    final result = await notifier.confirm(msg);
    showResult(
      messenger,
      result,
      onUndo: msg.canUndo ? () => notifier.undo(msg) : null,
    );
  }

  static void showResult(
    ScaffoldMessengerState messenger,
    String text, {
    VoidCallback? onUndo,
  }) {
    messenger.showSnackBar(
      AppSnackBar(
        content: Text(text),
        // An action makes SnackBars persist by default; Undo is optional,
        // so let it time out like any other confirmation.
        action:
            onUndo == null
                ? null
                : SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
  }

  @override
  ConsumerState<BillReviewSheet> createState() => _BillReviewSheetState();
}

/// One editable value and where it sits in the message (if it came from it).
class _Value<T> {
  T? value;
  int? start;
  int? end;

  /// The user chose "Type…" for this field.
  bool typing = false;

  _Value(this.value, this.start, this.end);

  void set(T? v, [FieldMatch? from]) {
    value = v;
    start = from?.start;
    end = from?.end;
    typing = false;
  }
}

class _BillReviewSheetState extends ConsumerState<BillReviewSheet> {
  late String? _cardId = m.cardId;
  late final _total = _Value<double>(m.totalAmount, m.totalStart, m.totalEnd);
  late final _min = _Value<double>(m.minAmount, m.minStart, m.minEnd);
  late final _date = _Value<DateTime>(m.dueDate, m.dateStart, m.dateEnd);
  late final List<AmountOption> _amounts = BillReader.amounts(m.body);
  late final List<DateOption> _dates = BillReader.dates(m.body, m.receivedAt);
  bool _busy = false;

  DetectedMessageModel get m => widget.message;

  bool get _canSave =>
      _cardId != null &&
      (_total.value ?? 0) > 0 &&
      (m.isPayment || _date.value != null);

  // ---------------------------------------------------------------- Actions

  Future<void> _save() async {
    if (!_canSave || _busy) return;
    setState(() => _busy = true);
    m
      ..cardId = _cardId
      ..totalAmount = _total.value
      ..totalStart = _total.start
      ..totalEnd = _total.end
      ..minAmount = _min.value
      ..minStart = _min.start
      ..minEnd = _min.end
      ..dueDate = _date.value
      ..dateStart = _date.start
      ..dateEnd = _date.end
      ..unsure = '';
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await BillReviewSheet.confirm(ref, messenger, m);
      navigator.pop();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(AppSnackBar(content: Text('Could not save: $e')));
    }
  }

  Future<void> _notABill() async {
    final notifier = ref.read(billDetectionProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await notifier.skip(m);
    BillReviewSheet.showResult(
      messenger,
      'Moved to Skipped',
      onUndo: () => notifier.restore(m),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _date.value ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _date.set(DateTime.utc(picked.year, picked.month, picked.day)),
    );
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fmt = ref.watch(formatHelperProvider);
    final cards =
        (ref.watch(creditCardProvider).valueOrNull ?? const <CreditCardModel>[])
            .where((c) => !c.isArchived)
            .toList();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final unread = m.totalAmount == null && (m.isPayment || m.dueDate == null);
    final title =
        m.isPayment
            ? 'Payment found'
            : unread
            ? 'Fill in this bill'
            : m.isReady
            ? 'Bill found'
            : 'Check this bill';

    return Padding(
      // Keep the fields above the keyboard while typing.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder:
            (context, scroll) => Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    children: [
                      Text(title, style: theme.textTheme.headlineSmall),
                      Text(
                        '${BillDetectionUi.bankName(m)} · '
                        '${BillDetectionUi.dateFormat.format(m.receivedAt.toLocal())}',
                        style: muted,
                      ),
                      const SizedBox(height: 12),
                      _messageBox(theme),
                      const SizedBox(height: 8),
                      _cardField(theme, cards),
                      _amountField(
                        theme,
                        fmt,
                        label: m.isPayment ? 'Amount paid' : 'Total due',
                        field: _total,
                      ),
                      if (!m.isPayment)
                        _amountField(
                          theme,
                          fmt,
                          label: 'Minimum due',
                          field: _min,
                          optional: true,
                        ),
                      _dateField(theme, cards),
                      if (m.isPayment) _paymentInfo(theme, fmt),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : _notABill,
                          child: Text(
                            m.isPayment ? 'Not a payment' : 'Not a bill',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _canSave && !_busy ? _save : null,
                          child: Text(_saveLabel()),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
      ),
    );
  }

  double? get _leftAfterPayment {
    if (!m.isPayment || _cardId == null || _total.value == null) return null;
    final open = BillMatcher.findOpenBill(
      payments: PaymentStorage.getBox().values.toList(),
      cardId: _cardId!,
    );
    if (open == null) return null;
    return BillMatcher.outstanding(open) - _total.value!;
  }

  String _saveLabel() {
    if (!m.isPayment) return 'Add to dues';
    final left = _leftAfterPayment;
    return left != null && left > 0.009 ? 'Record partial' : 'Mark paid';
  }

  /// The message with the chosen values highlighted.
  Widget _messageBox(ThemeData theme) {
    final body = m.body;
    final ranges = <(int, int, Color)>[
      if (_total.start != null)
        (_total.start!, _total.end!, BillDetectionUi.amountColor(context)),
      if (_min.start != null)
        (_min.start!, _min.end!, BillDetectionUi.minColor(context)),
      if (_date.start != null)
        (_date.start!, _date.end!, BillDetectionUi.dateColor(context)),
      if (m.cardStart != null)
        (m.cardStart!, m.cardEnd!, BillDetectionUi.cardColor(context)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    final spans = <TextSpan>[];
    var at = 0;
    for (final (start, end, color) in ranges) {
      if (start < at || end > body.length) continue;
      spans
        ..add(TextSpan(text: body.substring(at, start)))
        ..add(
          TextSpan(
            text: body.substring(start, end),
            style: TextStyle(backgroundColor: color),
          ),
        );
      at = end;
    }
    spans.add(TextSpan(text: body.substring(at)));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text.rich(
        TextSpan(children: spans),
        style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
      ),
    );
  }

  Widget _section(
    ThemeData theme, {
    required String label,
    required bool missing,
    String hint = '',
    required Widget child,
  }) {
    final style = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: style)),
              Text(
                missing ? 'needed' : hint,
                style:
                    missing
                        ? style?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w700,
                        )
                        : style,
              ),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _cardField(ThemeData theme, List<CreditCardModel> cards) {
    final known = cards.any((c) => c.id == _cardId);
    return _section(
      theme,
      label: 'Card',
      missing: !known,
      child: DropdownButtonFormField<String>(
        initialValue: known ? _cardId : null,
        isExpanded: true,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          isDense: true,
        ),
        hint: const Text('Choose card…'),
        items: [
          for (final c in cards)
            DropdownMenuItem(
              value: c.id,
              child: Text(
                BillDetectionUi.cardLabel(c),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (v) => setState(() => _cardId = v),
      ),
    );
  }

  Widget _amountField(
    ThemeData theme,
    FormatHelper fmt, {
    required String label,
    required _Value<double> field,
    bool optional = false,
  }) {
    // The same value written twice is one choice.
    final options =
        <double, AmountOption>{
          for (final a in _amounts.reversed) a.value: a,
        }.values.toList().reversed.toList();
    final fromMessage = options.any((a) => a.value == field.value);
    final typed = field.value != null && !fromMessage;
    final showInput = field.typing || typed || options.isEmpty;

    return _section(
      theme,
      label: label,
      missing: !optional && (field.value ?? 0) <= 0,
      hint:
          optional
              ? 'optional'
              : (fromMessage ? 'from message' : 'typed by you'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (options.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final a in options)
                  ChoiceChip(
                    label: Text(fmt.formatCurrency(a.value)),
                    selected: !field.typing && field.value == a.value,
                    onSelected:
                        (_) => setState(() => field.set(a.value, a.match)),
                  ),
                if (optional)
                  ChoiceChip(
                    label: const Text('None'),
                    selected: !field.typing && field.value == null,
                    onSelected: (_) => setState(() => field.set(null)),
                  ),
                ChoiceChip(
                  label: const Text('Type…'),
                  selected: field.typing || typed,
                  onSelected: (_) => setState(() => field.typing = true),
                ),
              ],
            ),
          if (showInput)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TextFormField(
                initialValue: typed ? _plain(field.value!) : null,
                autofocus: field.typing,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  hintText: 'Amount',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                // Keeps [typing] so the box stays while the user types.
                onChanged:
                    (text) => setState(() {
                      field.value = BillReader.parseAmount(text);
                      field.start = field.end = null;
                      field.typing = true;
                    }),
              ),
            ),
        ],
      ),
    );
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _dateField(ThemeData theme, List<CreditCardModel> cards) {
    final options =
        <DateTime, DateOption>{
          for (final d in _dates.reversed) d.date: d,
        }.values.toList().reversed.toList();
    final card = BillDetectionUi.card(cards, _cardId);
    final usual =
        m.isPayment || card == null
            ? null
            : BillDetectionUi.usualDueDate(card, m.receivedAt.toLocal());
    final received = m.receivedAt.toLocal();
    final receivedDay = DateTime.utc(
      received.year,
      received.month,
      received.day,
    );
    final value = _date.value;
    final listed =
        value != null &&
        (options.any((d) => d.date == value) ||
            value == usual ||
            (m.isPayment && value == receivedDay));
    final statementDate = _dates.where((d) => d.isStatementDate).firstOrNull;

    Widget chip(String label, DateTime date, [FieldMatch? from]) => ChoiceChip(
      label: Text(label),
      selected: value == date,
      onSelected: (_) => setState(() => _date.set(date, from)),
    );

    return _section(
      theme,
      label: m.isPayment ? 'Paid on' : 'Due date',
      missing: !m.isPayment && value == null,
      hint: m.isPayment && value == null ? 'date received' : '',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final d in options)
                chip(
                  d.relativeDays == null
                      ? BillDetectionUi.dateFormat.format(d.date)
                      : '${BillDetectionUi.shortDate.format(d.date)} '
                          '(${d.relativeDays} days)',
                  d.date,
                  d.match,
                ),
              if (usual != null && !options.any((d) => d.date == usual))
                chip(
                  "Card's usual: ${BillDetectionUi.shortDate.format(usual)}",
                  usual,
                ),
              if (m.isPayment && !options.any((d) => d.date == receivedDay))
                chip(
                  'Received: ${BillDetectionUi.shortDate.format(receivedDay)}',
                  receivedDay,
                ),
              ChoiceChip(
                avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(
                  value != null && !listed
                      ? BillDetectionUi.dateFormat.format(value)
                      : 'Pick date',
                ),
                selected: value != null && !listed,
                showCheckmark: false,
                onSelected: (_) => _pickDate(),
              ),
            ],
          ),
          if (!m.isPayment && value == null && statementDate != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'The ${BillDetectionUi.shortDate.format(statementDate.date)} '
                'date looks like the statement date, so it is not pre-filled.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _paymentInfo(ThemeData theme, FormatHelper fmt) {
    if (_cardId == null || _total.value == null) return const SizedBox.shrink();
    final open = BillMatcher.findOpenBill(
      payments: PaymentStorage.getBox().values.toList(),
      cardId: _cardId!,
    );
    final String title;
    final String text;
    if (open == null) {
      title = 'No open bill';
      text = 'There is no unpaid bill for this card to apply this payment to.';
    } else {
      final owed = BillMatcher.outstanding(open);
      final left = owed - _total.value!;
      title = left > 0.009 ? 'Partial payment' : 'Paid in full';
      text =
          'Outstanding ${fmt.formatCurrency(owed)} − paid ${fmt.formatCurrency(_total.value!)} → '
          '${left > 0.009 ? '${fmt.formatCurrency(left)} left, due ${BillDetectionUi.dateFormat.format(open.dueDate.toLocal())}' : 'nothing left'}';
    }
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(top: 12),
      color: theme.colorScheme.primaryContainer,
      child: ListTile(
        title: Text(title, style: theme.textTheme.titleSmall),
        subtitle: Text(text),
      ),
    );
  }
}
