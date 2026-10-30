import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:card_nudge/presentation/providers/format_provider.dart';
import 'package:card_nudge/presentation/providers/user_provider.dart';
import 'package:card_nudge/services/navigation_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/credit_card_provider.dart';
import '../providers/payment_provider.dart';
import '../widgets/payment_due_entry_bottom_sheet.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/credit_card_details_list_tile.dart';
import '../widgets/payment_summary_display_card.dart';
import '../widgets/payment_history_bottom_sheet.dart';
import 'benefits_summary_screen.dart';
import 'card_card_form_screen.dart';
import 'emi_calculator_screen.dart';

class CardDetailsScreen extends ConsumerWidget {
  final CreditCardModel card;

  const CardDetailsScreen({super.key, required this.card});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final paymentsAsync = ref.watch(paymentProvider);
    final cardsAsync = ref.watch(creditCardProvider);

    // Watch creditCardProvider so Billing & Due dates update reactively when payment is made
    final currentCard =
        cardsAsync.valueOrNull?.where((c) => c.id == card.id).firstOrNull ??
        card;

    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          label: context.l10n.cardDetailsTitle,
          child: Text(currentCard.name, style: theme.textTheme.titleLarge),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.smart_toy_outlined,
              semanticLabel: context.l10n.cardBenefits,
              color: theme.colorScheme.onSurface,
            ),
            onPressed:
                () => NavigationService.navigateTo(
                  context,
                  BenefitsSummaryScreen(card: currentCard),
                ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: theme.colorScheme.onSurface),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            color: theme.colorScheme.surface,
            elevation: 8,
            itemBuilder:
                (context) => [
                  PopupMenuItem(
                    value: 'emi',
                    child: Row(
                      children: [
                        Icon(
                          Icons.calculate_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        const Text('EMI Calculator'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit, color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        Text(context.l10n.editCard),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: currentCard.isArchived ? 'unarchive' : 'archive',
                    child: Row(
                      children: [
                        Icon(
                          currentCard.isArchived
                              ? Icons.unarchive
                              : Icons.archive,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          currentCard.isArchived
                              ? context.l10n.buttonUnarchive
                              : context.l10n.archiveCard,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(Icons.delete, color: Colors.red),
                        const SizedBox(width: 12),
                        Text(
                          context.l10n.deleteCard,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ],
                    ),
                  ),
                ],
            onSelected:
                (value) => _handleMenuAction(context, ref, value, currentCard),
          ),
        ],
      ),
      floatingActionButton: Semantics(
        label: context.l10n.addPaymentDue,
        child: FloatingActionButton.extended(
          onPressed:
              () => NavigationService.showBottomSheet(
                context: context,
                builder:
                    (context) => PaymentDueEntryBottomSheet(card: currentCard),
              ),
          icon: const Icon(Icons.add),
          label: Text(context.l10n.addDueButton),
          tooltip: context.l10n.addPaymentDue,
        ),
      ),
      body: paymentsAsync.when(
        data: (payments) {
          // AG TODO: Update to supporting one upcoming payment per card.
          final upcoming =
              payments
                  .where((p) => p.cardId == currentCard.id && !p.isPaid)
                  .toList();
          final history =
              payments
                  .where((p) => p.cardId == currentCard.id && p.isPaid)
                  .toList();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(paymentProvider);
              ref.invalidate(creditCardProvider);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Semantics(
                  label: '${context.l10n.cardLabel}: ${currentCard.name}',
                  child: CreditCardDetailsListTile(cardId: currentCard.id),
                ),

                const SizedBox(height: 18),
                buildBillingDueInfoBox(context, ref, currentCard),
                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        label: context.l10n.upcomingPayment,
                        child: Text(
                          context.l10n.upcomingPayment,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    if (upcoming.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.edit),
                        tooltip: context.l10n.editCard,
                        onPressed: () {
                          NavigationService.showBottomSheet(
                            context: context,
                            builder:
                                (context) => PaymentDueEntryBottomSheet(
                                  card: currentCard,
                                  payment: upcoming.first,
                                ),
                          );
                        },
                      ),
                    if (upcoming.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        tooltip: context.l10n.deleteCard,
                        onPressed: () {
                          _showDeletePaymentConfirmation(
                            context,
                            ref,
                            upcoming.first,
                          );
                        },
                      ),
                  ],
                ),
                if (upcoming.isEmpty) const SizedBox(height: 8),
                if (upcoming.isEmpty)
                  Builder(
                    builder: (context) {
                      String message;
                      final now = DateTime.now();
                      if (currentCard.billingDate.isAfter(now)) {
                        final daysUntilBilling = currentCard.billingDate
                            .differenceInDaysCeil(now);
                        message = context.l10n.nextBillingDateMessage(
                          daysUntilBilling,
                        );
                      } else {
                        message = context.l10n.noUpcomingDueMessage;
                      }

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withAlpha(26),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info, color: theme.colorScheme.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Semantics(
                                label: message,
                                child: Text(
                                  message,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  )
                else
                  Semantics(
                    label: context.l10n.upcomingPaymentCard,
                    child: GestureDetector(
                      onTap:
                          () => NavigationService.showBottomSheet(
                            context: context,
                            builder:
                                (context) => PaymentHistoryBottomSheet(
                                  payment: upcoming.first,
                                  card: currentCard,
                                  isAutoDebit: currentCard.isAutoDebitEnabled,
                                ),
                          ),
                      child: PaymentSummaryDisplayCard(payment: upcoming.first),
                    ),
                  ),
                const SizedBox(height: 24),
                Semantics(
                  label: context.l10n.paymentHistory,
                  child: Text(
                    context.l10n.paymentHistory,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),
                if (history.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withAlpha(26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.payments_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            label: context.l10n.noPastPayments,
                            child: Text(
                              context.l10n.noPastPayments,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  _listPayment(history),
              ],
            ),
          );
        },
        loading: () => const Center(child: CreditCardColorDotIndicator()),
        error:
            (error, stack) => Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Semantics(
                    label: context.l10n.paymentLoadError,
                    child: Text(
                      '${context.l10n.paymentLoadError}: $error',
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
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
    );
  }

  ListView _listPayment(List<PaymentModel> paymentHistory) {
    final sortedHistory = [...paymentHistory]..sort((a, b) {
      final dateA = a.paymentDate ?? a.dueDate;
      final dateB = b.paymentDate ?? b.dueDate;
      return dateB.compareTo(dateA);
    });
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: sortedHistory.length,
      separatorBuilder: (_, __) => const SizedBox(height: 0),
      itemBuilder: (context, index) {
        final payment = sortedHistory[index];
        return Semantics(
          label: '${context.l10n.paymentHistoryItem}: ${payment.paidAmount}',
          child: PaymentSummaryDisplayCard(payment: payment),
        );
      },
    );
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    String value,
    CreditCardModel currentCard,
  ) async {
    final user = ref.watch(userProvider)!;

    switch (value) {
      case 'emi':
        NavigationService.navigateTo(
          context,
          EmiCalculatorScreen(initialCardId: currentCard.id),
        );
        break;
      case 'edit':
        NavigationService.navigateTo(
          context,
          CreditCardFormScreen(card: currentCard, user: user),
        );
        break;
      case 'delete':
        _showDeleteConfirmation(context, ref, currentCard);
        break;
      case 'archive':
        await ref.read(creditCardProvider.notifier).markArchive(currentCard.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.cardArchivedSuccess)),
        );
        NavigationService.pop(context);
        break;
      case 'unarchive':
        await ref
            .read(creditCardProvider.notifier)
            .markUnarchive(currentCard.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.cardUnarchivedSuccess)),
        );
        NavigationService.pop(context);
        break;
    }
  }

  void _showDeleteConfirmation(
    BuildContext context,
    WidgetRef ref,
    CreditCardModel currentCard,
  ) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Semantics(
              label: context.l10n.deleteCardConfirmation,
              child: Text(context.l10n.deleteCardConfirmation),
            ),
            content: Text(context.l10n.deleteCardMessage),
            actions: [
              TextButton(
                onPressed: () => NavigationService.pop(context),
                child: Semantics(
                  label: context.l10n.cancelButton,
                  child: Text(context.l10n.cancelButton),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () async {
                  try {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.l10n.cardDeletedSuccess)),
                    );
                    NavigationService.pop(context); // Close dialog
                    NavigationService.pop(context); // Return to CardListScreen
                    await ref
                        .read(creditCardProvider.notifier)
                        .delete(currentCard.id);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('${context.l10n.cardDeleteError}: $e'),
                      ),
                    );
                  }
                },
                child: Semantics(
                  label: context.l10n.deleteButton,
                  child: Text(context.l10n.deleteButton),
                ),
              ),
            ],
          ),
    );
  }

  void _showDeletePaymentConfirmation(
    BuildContext context,
    WidgetRef ref,
    PaymentModel payment,
  ) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Semantics(
              label: context.l10n.deletePaymentConfirmation,
              child: Text(context.l10n.deletePaymentConfirmation),
            ),
            content: Text(context.l10n.deletePaymentMessage),
            actions: [
              TextButton(
                onPressed: () => NavigationService.pop(context),
                child: Semantics(
                  label: context.l10n.cancelButton,
                  child: Text(context.l10n.cancelButton),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () async {
                  try {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(context.l10n.paymentDeletedSuccess),
                      ),
                    );
                    NavigationService.pop(context);
                    await ref.read(paymentProvider.notifier).delete(payment.id);

                    ref.invalidate(paymentProvider);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          context.l10n.deletePaymentError(e.toString()),
                        ),
                      ),
                    );
                  }
                },
                child: Semantics(
                  label: context.l10n.deleteButton,
                  child: Text(context.l10n.deleteButton),
                ),
              ),
            ],
          ),
    );
  }

  Widget buildBillingDueInfoBox(
    BuildContext context,
    WidgetRef ref,
    CreditCardModel card,
  ) {
    final theme = Theme.of(context);
    final formatHelper = ref.watch(formatHelperProvider);
    final l10n = context.l10n;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withAlpha(26),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label:
                      '${l10n.billingDateLabel}: ${formatHelper.formatDate(card.billingDate, format: 'MMM d, yyyy')}',
                  child: Text(
                    l10n.billingDateLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Semantics(
                  label:
                      '${l10n.billingDateLabel}: ${formatHelper.formatDate(card.billingDate, format: 'MMM d, yyyy')}',
                  child: Text(
                    formatHelper.formatDate(
                      card.billingDate,
                      format: 'MMM d, yyyy',
                    ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.end, // Align right for due date
              children: [
                Semantics(
                  label:
                      '${l10n.dueDateLabel}: ${formatHelper.formatDate(card.dueDate, format: 'MMM d, yyyy')}',
                  child: Text(
                    l10n.dueDateLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Semantics(
                  label:
                      '${l10n.dueDateLabel}: ${formatHelper.formatDate(card.dueDate, format: 'MMM d, yyyy')}',
                  child: Text(
                    formatHelper.formatDate(
                      card.dueDate,
                      format: 'MMM d, yyyy',
                    ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
