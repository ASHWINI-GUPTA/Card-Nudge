import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/hive/models/credit_card_model.dart';
import '../../../data/hive/models/detected_message_model.dart';
import '../../../services/bill_detection/bill_reader.dart';

/// Small shared helpers for the bill detection screens.
class BillDetectionUi {
  BillDetectionUi._();

  static final dateFormat = DateFormat('d MMM yyyy');
  static final shortDate = DateFormat('d MMM');

  static Color amountColor(BuildContext c) => _tint(c, Colors.green);
  static Color minColor(BuildContext c) => _tint(c, Colors.blue);
  static Color dateColor(BuildContext c) => _tint(c, Colors.purple);
  static Color cardColor(BuildContext c) => _tint(c, Colors.amber);

  static Color _tint(BuildContext c, MaterialColor color) {
    final dark = Theme.of(c).brightness == Brightness.dark;
    return dark ? color.shade700.withValues(alpha: 0.55) : color.shade100;
  }

  static CreditCardModel? card(List<CreditCardModel> cards, String? id) {
    if (id == null) return null;
    for (final c in cards) {
      if (c.id == id) return c;
    }
    return null;
  }

  static String cardLabel(CreditCardModel c) => '${c.name} ••${c.last4Digits}';

  static String bankName(DetectedMessageModel m) =>
      BillReader.bankDisplayNames[m.bankKey] ??
      (m.sender.isNotEmpty ? m.sender : 'Bank message');

  static String kindLabel(DetectedMessageModel m) => switch (m.intent) {
    'statement' => 'Statement',
    'reminder' => 'Reminder',
    'payment' => 'Payment',
    _ => 'Message',
  };

  /// Short label for the chip: what the message still needs.
  static String statusLabel(DetectedMessageModel m) => switch (m.status) {
    DetectionStatus.review => _reviewLabel(m),
    DetectionStatus.added => 'Added to dues',
    DetectionStatus.paid => 'Marked paid',
    DetectionStatus.partial => 'Partial payment',
    DetectionStatus.reminder => 'Already tracked',
    DetectionStatus.info => 'Noted',
    DetectionStatus.duplicate => 'Duplicate',
    DetectionStatus.skipped || DetectionStatus.dismissed => 'Skipped',
    _ => m.status,
  };

  static String _reviewLabel(DetectedMessageModel m) {
    if (m.isReady) return 'Ready';
    final noDate = !m.isPayment && m.dueDate == null;
    if (m.totalAmount == null && noDate) return "Couldn't read";
    if (m.totalAmount == null) return 'Add amount';
    if (noDate) return 'Add due date';
    if (m.cardId == null) return 'Pick card';
    return 'Check values';
  }

  /// The next time the card's usual due day falls on or after [from].
  static DateTime usualDueDate(CreditCardModel card, DateTime from) {
    final day = card.dueDate.toLocal().day;
    DateTime inMonth(int monthsAhead) {
      final last = DateTime.utc(from.year, from.month + monthsAhead + 1, 0).day;
      return DateTime.utc(
        from.year,
        from.month + monthsAhead,
        day > last ? last : day,
      );
    }

    final today = DateTime.utc(from.year, from.month, from.day);
    final thisMonth = inMonth(0);
    return thisMonth.isBefore(today) ? inMonth(1) : thisMonth;
  }
}

class DetectionStatusChip extends StatelessWidget {
  final DetectedMessageModel message;
  const DetectionStatusChip({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (bg, fg) = switch (message.status) {
      DetectionStatus.review when message.isReady => (
        cs.primaryContainer,
        cs.onPrimaryContainer,
      ),
      DetectionStatus.review => (cs.tertiaryContainer, cs.onTertiaryContainer),
      DetectionStatus.added ||
      DetectionStatus.paid => (cs.primaryContainer, cs.onPrimaryContainer),
      DetectionStatus.partial => (
        cs.secondaryContainer,
        cs.onSecondaryContainer,
      ),
      _ => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    return BillChip(
      label: BillDetectionUi.statusLabel(message),
      background: bg,
      foreground: fg,
    );
  }
}

class BillChip extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;
  const BillChip({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
