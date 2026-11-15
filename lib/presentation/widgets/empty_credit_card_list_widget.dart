import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/services/navigation_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/user_provider.dart';
import '../screens/card_card_form_screen.dart';
import 'app_graphic_widget.dart';

class EmptyCreditCardListWidget extends StatelessWidget {
  const EmptyCreditCardListWidget({
    super.key,
    required this.context,
    required this.ref,
  });

  final BuildContext context;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    return AppGraphicPlaceholder(
      graphic: CardNudgeGraphicType.emptyCards,
      title: context.l10n.cardsScreenEmptyStateTitle,
      subtitle:
          'Add your credit cards to effortlessly track billing cycles, credit limits, and smart payment reminders.',
      actionLabel: context.l10n.buttonAddCard,
      actionIcon: Icons.add_card_rounded,
      onAction: () {
        if (user != null) {
          NavigationService.navigateTo(
            context,
            CreditCardFormScreen(user: user),
          );
        }
      },
    );
  }
}
