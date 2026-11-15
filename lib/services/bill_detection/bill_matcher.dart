import '../../data/hive/models/bank_model.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/payment_model.dart';
import 'bill_reader.dart';

class CardMatch {
  final String? cardId;

  /// Human-readable reason, shown in the inbox when the card is unclear.
  final String reason;

  const CardMatch(this.cardId, this.reason);
}

/// Matches a [BillReading] to the user's data. Stateless and synchronous so
/// it can be unit tested without Hive or Riverpod.
class BillMatcher {
  BillMatcher._();

  /// Cycle window used to recognise reminders for a bill that is already
  /// tracked (statement + TAD reminder + autopay reminder...).
  static const cycleToleranceDays = 15;

  static bool cardBelongsToBank(
    CreditCardModel card,
    String bankKey,
    List<BankModel> banks,
  ) {
    final hints = BillReader.bankNameHints[bankKey] ?? const <String>[];
    BankModel? bank;
    for (final b in banks) {
      if (b.id == card.bankId) {
        bank = b;
        break;
      }
    }
    final haystack =
        '${bank?.name ?? ''} ${bank?.code ?? ''} ${card.name}'.toLowerCase();
    return hints.any(haystack.contains);
  }

  static CardMatch matchCard({
    required BillReading reading,
    required List<CreditCardModel> cards,
    required List<BankModel> banks,
  }) {
    final active = cards.where((c) => !c.isArchived).toList();
    final last4 = reading.card?.last4;
    if (last4 != null) {
      for (final c in active) {
        final digits = c.last4Digits.replaceAll(RegExp(r'\D'), '');
        if (digits.isNotEmpty && (digits == last4 || digits.endsWith(last4))) {
          return CardMatch(c.id, 'Matched by last 4 digits');
        }
      }
    }
    final bankKey = reading.bankKey;
    if (bankKey != null) {
      final ofBank =
          active.where((c) => cardBelongsToBank(c, bankKey, banks)).toList();
      final bankName = BillReader.bankDisplayNames[bankKey] ?? bankKey;
      if (ofBank.length == 1) {
        return CardMatch(ofBank.first.id, 'Your only $bankName card');
      }
      if (ofBank.length > 1) {
        return CardMatch(null, 'You have ${ofBank.length} $bankName cards. Which one?');
      }
    }
    if (last4 != null) {
      return CardMatch(null, 'No card ending in $last4. Which card?');
    }
    return const CardMatch(null, 'Which card?');
  }

  /// An existing bill for the same card in the same cycle, if any.
  static PaymentModel? findSameCycle({
    required List<PaymentModel> payments,
    required String cardId,
    required DateTime dueDate,
  }) {
    for (final p in payments) {
      if (p.cardId != cardId) continue;
      final diff = p.dueDate.difference(dueDate).inDays.abs();
      if (diff <= cycleToleranceDays) return p;
    }
    return null;
  }

  /// The bill a payment confirmation should be applied to: the earliest bill
  /// for the card that still has an amount outstanding (unpaid, or
  /// partially paid).
  static PaymentModel? findOpenBill({
    required List<PaymentModel> payments,
    required String cardId,
  }) {
    final open = payments
        .where((p) =>
            p.cardId == cardId &&
            (!p.isPaid || p.isPartiallyPaid) &&
            outstanding(p) > 0.009)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return open.isEmpty ? null : open.first;
  }

  /// What is still owed on a bill.
  static double outstanding(PaymentModel p) =>
      p.isPaid ? p.remainingAmount : p.dueAmount;
}
