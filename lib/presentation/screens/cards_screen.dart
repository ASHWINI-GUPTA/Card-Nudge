import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:card_nudge/presentation/screens/spend_analysis_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/navigation_service.dart';
import '../providers/credit_card_provider.dart';
import '../providers/filter_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/setting_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/credit_card_details_list_tile.dart';
import '../widgets/empty_credit_card_list_widget.dart';
import '../widgets/data_sync_progress_bar.dart';
import 'card_card_form_screen.dart';
import 'card_details_screen.dart';
import 'archived_cards_screen.dart';

class CardsScreen extends ConsumerWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardsAsync = ref.watch(creditCardProvider);
    final theme = Theme.of(context);
    final user = ref.watch(userProvider);
    if (user == null) {
      return const SizedBox.shrink();
    }

    final activeFilter = ref.watch(activeCardFilterProvider);
    final setting = ref.watch(settingsProvider);
    final threshold = (setting.utilizationAlertThreshold ?? 30) / 100;
    final payments = ref.watch(paymentProvider).valueOrNull ?? [];
    final unpaidPayments = payments.where((p) => !p.isPaid).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.l10n.cardsScreenTitle,
          style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: context.l10n.archivedCardsTitle,
            icon: const Icon(Icons.archive_outlined),
            color: Colors.white,
            onPressed:
                () => NavigationService.navigateTo(
                  context,
                  const ArchivedCardsScreen(),
                ),
          ),
          IconButton(
            tooltip: context.l10n.spendAnalysisTitle,
            icon: const Icon(Icons.analytics_outlined),
            color: Colors.white,
            onPressed:
                () => NavigationService.navigateTo(
                  context,
                  const SpendAnalysisScreen(),
                ),
          ),
        ],
        backgroundColor: theme.primaryColor,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: DataSynchronizationProgressBar(),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(creditCardProvider);
          ref.invalidate(paymentProvider);
        },
        child: cardsAsync.when(
          data: (cards) {
            final activeCards =
                cards.where((card) => !card.isArchived).toList();

            if (activeCards.isEmpty) {
              return EmptyCreditCardListWidget(context: context, ref: ref);
            }

            final now = DateTime.now();

            int daysInMonth(int year, int month) =>
                DateTime(year, month + 1, 0).day;

            DateTime safeDate(int year, int month, int day) {
              final dim = daysInMonth(year, month);
              return DateTime(year, month, day > dim ? dim : day);
            }

            double getCardBalance(CreditCardModel card) {
              final cardPayments =
                  unpaidPayments.where((p) => p.cardId == card.id).toList();
              final cardDue = cardPayments.fold<double>(
                0.0,
                (sum, p) => sum + p.dueAmount,
              );
              return cardDue > 0
                  ? cardDue
                  : (card.currentUtilization > 0
                      ? card.currentUtilization
                      : 0.0);
            }

            // 1. Overdue
            bool isOverdue(CreditCardModel card) {
              final cardPayments =
                  unpaidPayments.where((p) => p.cardId == card.id).toList();
              final hasOverduePayment = cardPayments.any((p) => p.isOverdue);
              final balance = getCardBalance(card);
              final isCardPastDue = card.dueDate.isBefore(now) && balance > 0;
              return hasOverduePayment || isCardPastDue;
            }

            // 2. Due Soon (within 7 days)
            bool isDueSoon(CreditCardModel card) {
              final cardPayments =
                  unpaidPayments.where((p) => p.cardId == card.id).toList();
              final hasDueSoonPayment = cardPayments.any(
                (p) => p.isdueDateInNext7Days,
              );
              final balance = getCardBalance(card);
              final isCardDueSoon =
                  card.isDueIn7Days &&
                  !card.dueDate.isBefore(now) &&
                  balance > 0;
              return hasDueSoonPayment || isCardDueSoon;
            }

            // Helpers for billing dates
            DateTime getMostRecentBillingDate(CreditCardModel card) {
              final bDay = card.billingDate.day;
              if (now.day >= bDay) {
                return safeDate(now.year, now.month, bDay);
              } else {
                final prevMonth = now.month == 1 ? 12 : now.month - 1;
                final prevYear = now.month == 1 ? now.year - 1 : now.year;
                return safeDate(prevYear, prevMonth, bDay);
              }
            }

            DateTime getNextBillingDate(CreditCardModel card) {
              final bDay = card.billingDate.day;
              if (now.day < bDay) {
                return safeDate(now.year, now.month, bDay);
              } else {
                final nextMonth = now.month == 12 ? 1 : now.month + 1;
                final nextYear = now.month == 12 ? now.year + 1 : now.year;
                return safeDate(nextYear, nextMonth, bDay);
              }
            }

            // 3. Bill Ready (Statement generated, awaiting payment before due date)
            bool isBillReady(CreditCardModel card) {
              final cardPayments =
                  unpaidPayments.where((p) => p.cardId == card.id).toList();
              final hasStatementPayment = cardPayments.any(
                (p) => p.statementAmount > 0 || p.dueAmount > 0,
              );
              final mostRecentBilling = getMostRecentBillingDate(card);
              final isCycleClosed =
                  now.isAfter(mostRecentBilling) && !now.isAfter(card.dueDate);
              final balance = getCardBalance(card);
              return (hasStatementPayment || isCycleClosed) && balance > 0;
            }

            // 4. Bill Soon (Cycle closing in next 1 to 5 days)
            bool isBillSoon(CreditCardModel card) {
              final nextBilling = getNextBillingDate(card);
              final diff =
                  nextBilling
                      .difference(DateTime(now.year, now.month, now.day))
                      .inDays;
              return diff >= 0 && diff <= 5;
            }

            // 5. Fresh Cycle (Statement just generated in last 1 to 5 days)
            bool isFreshCycle(CreditCardModel card) {
              final mostRecent = getMostRecentBillingDate(card);
              final diff =
                  DateTime(
                    now.year,
                    now.month,
                    now.day,
                  ).difference(mostRecent).inDays;
              return diff >= 0 && diff <= 5;
            }

            // 6. Overutilized (> threshold of limit)
            bool isOverutilized(CreditCardModel card) {
              final balance = getCardBalance(card);
              final util =
                  card.creditLimit > 0 ? balance / card.creditLimit : 0.0;
              return util > threshold;
            }

            // 7. Auto-Debit Enabled
            bool isAutoDebit(CreditCardModel card) => card.isAutoDebitEnabled;

            // 8. Favorites
            bool isFavorite(CreditCardModel card) => card.isFavorite;

            final filteredCards = switch (activeFilter) {
              CardFilterType.overdue => activeCards.where(isOverdue).toList(),
              CardFilterType.dueSoon => activeCards.where(isDueSoon).toList(),
              CardFilterType.billReady =>
                activeCards.where(isBillReady).toList(),
              CardFilterType.billSoon => activeCards.where(isBillSoon).toList(),
              CardFilterType.freshCycle =>
                activeCards.where(isFreshCycle).toList(),
              CardFilterType.overutilized =>
                activeCards.where(isOverutilized).toList(),
              CardFilterType.autoDebit =>
                activeCards.where(isAutoDebit).toList(),
              CardFilterType.favorites =>
                activeCards.where(isFavorite).toList(),
              CardFilterType.all => activeCards,
            };

            final filterOptions = [
              (
                type: CardFilterType.all,
                label: 'All',
                count: activeCards.length,
                icon: null,
                color: theme.colorScheme.primary,
                selectedColor: null,
                alwaysVisible: true,
              ),
              (
                type: CardFilterType.overdue,
                label: 'Overdue',
                count: activeCards.where(isOverdue).length,
                icon: Icons.error_outline_rounded,
                color: theme.colorScheme.error,
                selectedColor: theme.colorScheme.errorContainer,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.dueSoon,
                label: 'Due Soon',
                count: activeCards.where(isDueSoon).length,
                icon: Icons.schedule_rounded,
                color: const Color(0xFFFF8F00),
                selectedColor: null,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.billReady,
                label: 'Bill Ready',
                count: activeCards.where(isBillReady).length,
                icon: Icons.receipt_long_rounded,
                color: const Color(0xFF00897B),
                selectedColor: null,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.billSoon,
                label: 'Bill in 5d',
                count: activeCards.where(isBillSoon).length,
                icon: Icons.timelapse_rounded,
                color: const Color(0xFF7E57C2),
                selectedColor: null,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.freshCycle,
                label: 'Fresh Cycle',
                count: activeCards.where(isFreshCycle).length,
                icon: Icons.auto_awesome_rounded,
                color: const Color(0xFF43A047),
                selectedColor: null,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.overutilized,
                label: 'Overutilized',
                count: activeCards.where(isOverutilized).length,
                icon: Icons.warning_amber_rounded,
                color: theme.colorScheme.error,
                selectedColor: theme.colorScheme.errorContainer,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.autoDebit,
                label: 'Auto-Debit',
                count: activeCards.where(isAutoDebit).length,
                icon: Icons.auto_mode_rounded,
                color: theme.colorScheme.primary,
                selectedColor: null,
                alwaysVisible: false,
              ),
              (
                type: CardFilterType.favorites,
                label: 'Favorites',
                count: activeCards.where(isFavorite).length,
                icon: Icons.star_rounded,
                color: const Color(0xFFFFB300),
                selectedColor: null,
                alwaysVisible: false,
              ),
            ];

            // Smart Visibility Rule:
            // Keep if alwaysVisible, OR currently active, OR count > 0!
            final visibleFilterOptions =
                filterOptions.where((opt) {
                  if (opt.alwaysVisible) return true;
                  if (activeFilter == opt.type) return true;
                  return opt.count > 0;
                }).toList();

            final (
              emptyTitle,
              emptySubtitle,
              emptyIcon,
            ) = switch (activeFilter) {
              CardFilterType.overdue => (
                'No Overdue Cards',
                'All your card payments are right on track! 🎉',
                Icons.check_circle_outline_rounded,
              ),
              CardFilterType.dueSoon => (
                'No Upcoming Dues',
                'You have no card dues expiring in the next 7 days.',
                Icons.event_available_rounded,
              ),
              CardFilterType.billReady => (
                'No Finalized Bills',
                'No new credit card statements waiting for payment.',
                Icons.receipt_long_outlined,
              ),
              CardFilterType.billSoon => (
                'No Cycles Closing Soon',
                'None of your cards have statements closing in the next 5 days.',
                Icons.timelapse_rounded,
              ),
              CardFilterType.freshCycle => (
                'No Fresh Cycles',
                'No statements cut in the last 5 days. Check back after your next bill date!',
                Icons.auto_awesome_outlined,
              ),
              CardFilterType.overutilized => (
                'No Overutilized Cards',
                'None of your cards are currently above your utilization limit! 🎉',
                Icons.health_and_safety_outlined,
              ),
              CardFilterType.autoDebit => (
                'No Auto-Debit Cards',
                'Enable auto-debit on a card to see it here for hands-free tracking.',
                Icons.autorenew_rounded,
              ),
              CardFilterType.favorites => (
                'No Favorite Cards',
                'Tap the star icon on any card to pin your favorites here.',
                Icons.star_outline_rounded,
              ),
              CardFilterType.all => (
                'No Cards Found',
                'Try adding a card to get started.',
                Icons.credit_card_off_rounded,
              ),
            };

            return Column(
              children: [
                // Filter Chips Bar with Smart Visibility
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children:
                          visibleFilterOptions.map((opt) {
                            final isSelected = activeFilter == opt.type;
                            final labelText =
                                opt.type == CardFilterType.all
                                    ? 'All (${opt.count})'
                                    : '${opt.label} (${opt.count})';

                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(labelText),
                                selected: isSelected,
                                avatar:
                                    opt.icon != null
                                        ? Icon(
                                          opt.icon,
                                          size: 16,
                                          color:
                                              isSelected
                                                  ? (opt.color ??
                                                      theme.colorScheme.primary)
                                                  : theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                        )
                                        : null,
                                selectedColor: opt.selectedColor,
                                onSelected: (_) {
                                  ref
                                      .read(activeCardFilterProvider.notifier)
                                      .state = isSelected
                                          ? CardFilterType.all
                                          : opt.type;
                                },
                              ),
                            );
                          }).toList(),
                    ),
                  ),
                ),

                // Card List or Filter Empty State
                Expanded(
                  child:
                      filteredCards.isEmpty
                          ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    emptyIcon,
                                    size: 52,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.6),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    emptyTitle,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    emptySubtitle,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      ref
                                          .read(
                                            activeCardFilterProvider.notifier,
                                          )
                                          .state = CardFilterType.all;
                                    },
                                    icon: const Icon(
                                      Icons.clear_all_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Show All Cards'),
                                  ),
                                ],
                              ),
                            ),
                          )
                          : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                            physics: const BouncingScrollPhysics(),
                            itemCount: filteredCards.length,
                            separatorBuilder:
                                (_, __) => const SizedBox(height: 0),
                            itemBuilder: (context, index) {
                              final card = filteredCards[index];
                              return GestureDetector(
                                onTap:
                                    () => NavigationService.navigateTo(
                                      context,
                                      CardDetailsScreen(card: card),
                                    ),
                                child: Semantics(
                                  label:
                                      '${context.l10n.cardsScreenTitle}: ${card.name}',
                                  child: CreditCardDetailsListTile(
                                    key: ValueKey(card.id),
                                    cardId: card.id,
                                  ),
                                ),
                              );
                            },
                          ),
                ),
              ],
            );
          },
          loading: () => const Center(child: CreditCardColorDotIndicator()),
          error:
              (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Semantics(
                      label: context.l10n.cardsScreenErrorTitle,
                      child: Text(
                        '${context.l10n.cardsScreenErrorTitle}: $error',
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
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
      ),
      floatingActionButton: Semantics(
        label: context.l10n.buttonAddCard,
        child: FloatingActionButton(
          onPressed:
              () => NavigationService.navigateTo(
                context,
                CreditCardFormScreen(user: user),
              ),
          tooltip: context.l10n.buttonAddCard,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
