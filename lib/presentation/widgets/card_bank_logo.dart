import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../providers/bank_provider.dart';
import 'credit_card_face.dart';

/// The logo of a card's bank, as shown in lists and legends.
class CardBankLogo extends ConsumerWidget {
  const CardBankLogo(this.card, {super.key, this.size = 32});

  final CreditCardModel card;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bank =
        ref
            .watch(bankProvider)
            .valueOrNull
            ?.where((b) => b.id == card.bankId)
            .firstOrNull;
    return BankLogo(bank: bank, size: size, radius: size * 0.28);
  }
}
