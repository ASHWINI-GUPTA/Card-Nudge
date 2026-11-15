import 'package:flutter/material.dart';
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

/// Review a detected bill or payment. Wrong values are fixed by tapping the
/// right word in the message, never by typing patterns.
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

  @override
  ConsumerState<BillReviewSheet> createState() => _BillReviewSheetState();
}

class _Val {
  double? amount;
  DateTime? date;
  int? start;
  int? end;
  _Val({this.amount, this.date, this.start, this.end});
}

class _BillReviewSheetState extends ConsumerState<BillReviewSheet> {
  late String? _cardId;
  late _Val _total;
  late _Val _min;
  late _Val _date;
  String? _armed; // 'total' | 'min' | 'date'
  final TaughtAnchors _taught = {};
  bool _remember = true;
  String? _hintError;
  bool _busy = false;

  DetectedMessageModel get m => widget.message;

  @override
  void initState() {
    super.initState();
    _cardId = m.cardId;
    _total = _Val(amount: m.totalAmount, start: m.totalStart, end: m.totalEnd);
    _min = _Val(amount: m.minAmount, start: m.minStart, end: m.minEnd);
    _date = _Val(date: m.dueDate, start: m.dateStart, end: m.dateEnd);
  }

  String _label(String key) => switch (key) {
    'total' => m.isPayment ? 'Amount paid' : 'Total due',
    'min' => 'Minimum due',
    _ => 'Due date',
  };

  bool get _canSave =>
      _cardId != null && _total.amount != null && (m.isPayment || _date.date != null);

  // ---------------------------------------------------------------- Tap

  void _onWordTap(int start, int end) {
    final key = _armed;
    if (key == null) return;
    final body = m.body;
    if (key == 'date') {
      final d = BillReader.dateAt(body, start);
      if (d == null) {
        setState(() => _hintError = "That word isn't a date. Try again.");
        return;
      }
      _date = _Val(date: d.date, start: d.start, end: d.end);
      _taught['date'] = BillReader.anchorBefore(body, d.start);
    } else {
      final word = body.substring(start, end);
      final match = RegExp(r'[0-9][0-9,]*(?:\.[0-9]{1,2})?').firstMatch(word);
      final value = match == null ? null : BillReader.parseAmount(match.group(0)!);
      if (match == null || value == null) {
        setState(() => _hintError = "That word isn't an amount. Try again.");
        return;
      }
      final s = start + match.start;
      final v = _Val(amount: value, start: s, end: start + match.end);
      if (key == 'total') {
        _total = v;
      } else {
        _min = v;
      }
      _taught[key] = BillReader.anchorBefore(body, s);
    }
    setState(() {
      _armed = null;
      _hintError = null;
    });
  }

  // ---------------------------------------------------------------- Save

  Future<void> _save() async {
    if (!_canSave || _busy) return;
    setState(() => _busy = true);
    m
      ..cardId = _cardId
      ..totalAmount = _total.amount
      ..totalStart = _total.start
      ..totalEnd = _total.end
      ..minAmount = _min.amount
      ..minStart = _min.start
      ..minEnd = _min.end
      ..dueDate = _date.date
      ..dateStart = _date.start
      ..dateEnd = _date.end;
    final notifier = ref.read(billDetectionProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final result = await notifier.confirm(
        m,
        taught: Map.of(_taught)..removeWhere((_, v) => v.isEmpty),
        remember: _remember,
      );
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(result),
          // An action makes SnackBars persist by default; Undo is optional,
          // so let it time out like any other confirmation.
          persist: false,
          duration: const Duration(seconds: 5),
          action:
              m.canUndo
                  ? SnackBarAction(label: 'Undo', onPressed: () => notifier.undo(m))
                  : null,
        ),
      );
    } catch (e) {
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Future<void> _dismiss() async {
    final notifier = ref.read(billDetectionProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await notifier.dismiss(m);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Dismissed'),
        persist: false,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => notifier.restoreDismissed(m),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fmt = ref.watch(formatHelperProvider);
    final cards = (ref.watch(creditCardProvider).valueOrNull ?? const <CreditCardModel>[])
        .where((c) => !c.isArchived)
        .toList();
    final fields = m.isPayment ? const ['total'] : const ['total', 'min', 'date'];
    final showRemember = _taught.isNotEmpty && m.bankKey != null;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              children: [
                Text(
                  m.isPayment ? 'Payment found' : 'Bill found',
                  style: theme.textTheme.headlineSmall,
                ),
                Text(
                  '${BillDetectionUi.bankName(m)} · ${m.sender} · '
                  '${BillDetectionUi.dateFormat.format(m.receivedAt.toLocal())}'
                  '${m.usedLearnedFormat ? ' · read with your learned format' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                _messageBox(theme),
                const SizedBox(height: 6),
                Text(
                  _hintError ??
                      (_armed != null
                          ? 'Tap the ${_label(_armed!).toLowerCase()} in the message above'
                          : 'Something wrong? Tap "Tap in message" and pick the right word.'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color:
                        _hintError != null
                            ? theme.colorScheme.error
                            : theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                _cardRow(theme, cards),
                for (final f in fields) _fieldRow(theme, fmt, f),
                if (m.isPayment) _paymentInfo(theme, fmt),
                if (showRemember)
                  Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(top: 12),
                    color: theme.colorScheme.tertiaryContainer,
                    child: CheckboxListTile(
                      value: _remember,
                      onChanged: (v) => setState(() => _remember = v ?? true),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'Remember how to read ${BillDetectionUi.bankName(m)} messages',
                        style: theme.textTheme.titleSmall,
                      ),
                      subtitle: const Text(
                        'Next time, this format is read automatically.',
                      ),
                    ),
                  ),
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
                    onPressed: _busy ? null : _dismiss,
                    child: const Text('Dismiss'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _canSave && !_busy ? _save : null,
                    child: Text(_saveLabel(fmt)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double? get _leftAfterPayment {
    if (!m.isPayment || _cardId == null || _total.amount == null) return null;
    final open = BillMatcher.findOpenBill(
      payments: PaymentStorage.getBox().values.toList(),
      cardId: _cardId!,
    );
    if (open == null) return null;
    return BillMatcher.outstanding(open) - _total.amount!;
  }

  String _saveLabel(FormatHelper fmt) {
    if (!m.isPayment) return 'Add to dues';
    final left = _leftAfterPayment;
    return left != null && left > 0.009 ? 'Record partial' : 'Mark paid';
  }

  Widget _messageBox(ThemeData theme) {
    final body = m.body;
    final ranges = <(int?, int?, Color)>[
      (_total.start, _total.end, BillDetectionUi.amountColor(context)),
      (_min.start, _min.end, BillDetectionUi.minColor(context)),
      (_date.start, _date.end, BillDetectionUi.dateColor(context)),
      (m.cardStart, m.cardEnd, BillDetectionUi.cardColor(context)),
    ];
    Color? colorFor(int s, int e) {
      for (final r in ranges) {
        if (r.$1 != null && r.$2 != null && r.$1! < e && r.$2! > s) return r.$3;
      }
      return null;
    }

    final words = RegExp(r'\S+').allMatches(body).toList();
    final armed = _armed != null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: armed ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
          width: armed ? 2 : 1,
        ),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final w in words)
            GestureDetector(
              onTap: armed ? () => _onWordTap(w.start, w.end) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                decoration: BoxDecoration(
                  color: colorFor(w.start, w.end),
                  borderRadius: BorderRadius.circular(4),
                  border: armed
                      ? Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                      )
                      : null,
                ),
                child: Text(w.group(0)!, style: theme.textTheme.bodyMedium),
              ),
            ),
        ],
      ),
    );
  }

  Widget _swatch(Color c) => Container(
    width: 8,
    height: 32,
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
  );

  Widget _cardRow(ThemeData theme, List<CreditCardModel> cards) {
    final known = cards.any((c) => c.id == _cardId);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _swatch(BillDetectionUi.cardColor(context)),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: known ? _cardId : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Card',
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
          ),
        ],
      ),
    );
  }

  Widget _fieldRow(ThemeData theme, FormatHelper fmt, String key) {
    final v = switch (key) {
      'total' => _total,
      'min' => _min,
      _ => _date,
    };
    final color = switch (key) {
      'total' => BillDetectionUi.amountColor(context),
      'min' => BillDetectionUi.minColor(context),
      _ => BillDetectionUi.dateColor(context),
    };
    final text =
        key == 'date'
            ? (v.date == null ? null : BillDetectionUi.dateFormat.format(v.date!))
            : (v.amount == null ? null : fmt.formatCurrency(v.amount!));
    final armed = _armed == key;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          _swatch(color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_label(key)}${_taught.containsKey(key) ? ' · fixed by you' : ''}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  text ?? (key == 'min' ? 'Not found (optional)' : 'Not found'),
                  style:
                      text == null
                          ? theme.textTheme.bodyMedium?.copyWith(
                            fontStyle: FontStyle.italic,
                            color: theme.colorScheme.error,
                          )
                          : theme.textTheme.titleMedium,
                ),
              ],
            ),
          ),
          armed
              ? FilledButton(
                onPressed: () => setState(() => _armed = null),
                child: const Text('Cancel'),
              )
              : OutlinedButton(
                onPressed:
                    () => setState(() {
                      _armed = key;
                      _hintError = null;
                    }),
                child: const Text('Tap in message'),
              ),
        ],
      ),
    );
  }

  Widget _paymentInfo(ThemeData theme, FormatHelper fmt) {
    if (_cardId == null || _total.amount == null) return const SizedBox.shrink();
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
      final left = owed - _total.amount!;
      title = left > 0.009 ? 'Partial payment' : 'Paid in full';
      text =
          'Outstanding ${fmt.formatCurrency(owed)} − paid ${fmt.formatCurrency(_total.amount!)} → '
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
