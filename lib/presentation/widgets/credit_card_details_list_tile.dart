import 'package:card_nudge/helper/date_extension.dart';
import 'package:card_nudge/presentation/providers/credit_card_provider.dart';
import 'package:card_nudge/presentation/providers/format_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../helper/app_localizations_extension.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/bank_model.dart';
import '../providers/bank_provider.dart';
import '../providers/payment_provider.dart';
import '../theme/app_theme.dart';
import 'credit_card_color_dot_indicator.dart';
import 'credit_card_face.dart';

class CreditCardDetailsListTile extends ConsumerWidget {
  final String cardId;

  const CreditCardDetailsListTile({super.key, required this.cardId});

  static const _cardHeight = 200.0;
  static const _padding = EdgeInsets.symmetric(vertical: 10.0, horizontal: 8.0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bankAsync = ref.watch(bankProvider);
    final cardAsync = ref.watch(creditCardProvider);

    return cardAsync.when(
      data: (cards) {
        final card = cards.where((c) => c.id == cardId).firstOrNull;
        if (card == null) {
          return const SizedBox.shrink();
        }
        return bankAsync.when(
          data: (banks) {
            final bank = banks.where((b) => b.id == card.bankId).firstOrNull;
            if (bank == null) {
              return const SizedBox(
                height: _cardHeight,
                child: Center(child: CreditCardColorDotIndicator()),
              );
            }

            return Semantics(
              button: true,
              label: '${context.l10n.cardDetailsTitle} ${card.name}',
              child: _buildCard(context, ref, theme, bank, card),
            );
          },
          loading:
              () => const SizedBox(
                height: _cardHeight,
                child: Center(child: CreditCardColorDotIndicator()),
              ),
          error:
              (error, _) => SizedBox(
                height: _cardHeight,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${context.l10n.bankDetailsLoadError}: $error',
                        style: theme.textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => ref.invalidate(bankProvider),
                        child: Text(context.l10n.retryButtonLabel),
                      ),
                    ],
                  ),
                ),
              ),
        );
      },
      loading:
          () => const SizedBox(
            height: _cardHeight,
            child: Center(child: CreditCardColorDotIndicator()),
          ),
      error:
          (error, _) => SizedBox(
            height: _cardHeight,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Card Load Error: $error',
                    style: theme.textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => ref.invalidate(creditCardProvider),
                    child: Text(context.l10n.buttonRetry),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
    BankModel bank,
    CreditCardModel card,
  ) {
    final paymentsAsync = ref.watch(paymentProvider);
    final formatHelper = ref.watch(formatHelperProvider);

    return Padding(
      padding: _padding,
      child: paymentsAsync.when(
        data: (payments) {
          final cardPayments =
              payments.where((p) => p.cardId == card.id).toList();
          final hasDue = cardPayments.any(
            (p) => !p.isPaid || p.isPartiallyPaid,
          );
          final dueAmount = cardPayments.fold<double>(
            0.0,
            (sum, payment) => sum + (payment.dueAmount),
          );
          final daysLeft = card.dueDate.differenceInDaysCeil(DateTime.now());
          final cs = theme.colorScheme;

          String? pill;
          DueUrgency urgency = DueUrgency.none;
          if (hasDue) {
            if (daysLeft < 0) {
              pill = 'Overdue ${-daysLeft}d';
              urgency = DueUrgency.overdue;
            } else if (daysLeft == 0) {
              pill = context.l10n.dueToday;
              urgency = DueUrgency.soon;
            } else {
              pill = '$daysLeft days';
              urgency = daysLeft <= 7 ? DueUrgency.soon : DueUrgency.ok;
            }
          }

          return Semantics(
            label: '${context.l10n.cardDetailsTitle} ${card.name}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CreditCardFace(
                  card: card,
                  bank: bank,
                  height: _cardHeight,
                  pillLabel: pill,
                  urgency: urgency,
                  autoDebit: card.isAutoDebitEnabled,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _infoTile(
                      context,
                      context.l10n.creditLimitLabel,
                      formatHelper.formatCurrency(
                        card.creditLimit,
                        decimalDigits: 0,
                      ),
                    ),
                    _infoTile(
                      context,
                      context.l10n.totalDue,
                      hasDue ? formatHelper.formatCurrency(dueAmount) : '0.00',
                      color: hasDue ? cs.error : context.status.success,
                    ),
                    hasDue
                        ? _infoTile(
                            context,
                            context.l10n.dueDateLabel,
                            formatHelper.formatDate(
                              card.dueDate,
                              format: 'd MMM',
                            ),
                          )
                        : _infoTile(
                            context,
                            context.l10n.billingDateLabel,
                            formatHelper.formatDate(
                              card.billingDate,
                              format: 'd MMM',
                            ),
                          ),
                  ],
                ),
              ],
            ),
          );
        },
        loading: () => const SizedBox(
          height: _cardHeight,
          child: Center(child: CreditCardColorDotIndicator()),
        ),
        error:
            (error, _) => SizedBox(
              height: _cardHeight,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${context.l10n.paymentLoadError}: $error',
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(paymentProvider),
                      child: Text(context.l10n.buttonRetry),
                    ),
                  ],
                ),
              ),
            ),
      ),
    );
  }

  /// One of three equal columns under the card face. Text shrinks to fit
  /// instead of overflowing at larger system font sizes.
  Widget _infoTile(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleMedium?.copyWith(
                color: color ?? theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
