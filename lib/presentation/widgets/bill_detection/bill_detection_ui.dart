import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/hive/models/credit_card_model.dart';
import '../../../data/hive/models/detected_message_model.dart';
import '../../../services/bill_detection/bill_reader.dart';

/// Small shared helpers for the bill detection screens.
class BillDetectionUi {
  BillDetectionUi._();

  static final dateFormat = DateFormat('d MMM yyyy');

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
      BillReader.bankDisplayNames[m.bankKey] ?? m.sender;

  static String kindLabel(DetectedMessageModel m) => switch (m.intent) {
    'statement' => 'Statement',
    'reminder' => 'Reminder',
    'payment' => 'Payment',
    _ => 'Message',
  };

  static String statusLabel(String status) => switch (status) {
    DetectionStatus.review => 'Needs a look',
    DetectionStatus.added => 'Added to dues',
    DetectionStatus.paid => 'Marked paid',
    DetectionStatus.partial => 'Partial payment',
    DetectionStatus.reminder => 'Already tracked',
    DetectionStatus.info => 'Noted',
    DetectionStatus.dismissed => 'Dismissed',
    _ => status,
  };
}

class DetectionStatusChip extends StatelessWidget {
  final String status;
  const DetectionStatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (bg, fg) = switch (status) {
      DetectionStatus.review => (cs.tertiaryContainer, cs.onTertiaryContainer),
      DetectionStatus.added ||
      DetectionStatus.paid => (cs.primaryContainer, cs.onPrimaryContainer),
      DetectionStatus.partial => (
        cs.secondaryContainer,
        cs.onSecondaryContainer,
      ),
      _ => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        BillDetectionUi.statusLabel(status),
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}
