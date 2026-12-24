import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:card_nudge/presentation/providers/filter_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/hive/models/bank_model.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/payment_model.dart';
import '../../services/navigation_service.dart';
import '../providers/bank_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/format_provider.dart';
import '../providers/payment_provider.dart';
import '../widgets/payment_due_entry_bottom_sheet.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/no_data_placeholder_widget.dart';
import '../widgets/empty_credit_card_list_widget.dart';
import '../widgets/payment_history_bottom_sheet.dart';
import '../widgets/data_sync_progress_bar.dart';
import '../widgets/all_dues_clear_widget.dart';
import '../widgets/bill_detection/detected_bills_banner.dart';
import '../providers/bill_detection_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/credit_card_face.dart';
import '../widgets/status_pill.dart';
import 'detected_bills_screen.dart';

/// A payment that belongs in the Paid list: actually settled, for an amount.
/// Skips "No payment due" placeholders and zero-amount entries.
bool _isSettled(PaymentModel p) =>
    p.isPaid &&
    !p.isNoPaymentRequired &&
    (p.paidAmount > 0 || p.dueAmount > 0);

/// 0 = Upcoming, 1 = Paid.
final _dueTabProvider = StateProvider<int>((ref) => 0);

class DueScreen extends ConsumerWidget {
  const DueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cardsAsync = ref.watch(creditCardProvider);
    final tab = ref.watch(_dueTabProvider);
    final allPayments = ref.watch(paymentProvider).valueOrNull ?? const [];
    final activeIds = (cardsAsync.valueOrNull ?? const [])
        .where((c) => !c.isArchived)
        .map((c) => c.id)
        .toSet();
    final upcomingCount =
        allPayments.where((p) => !p.isPaid && activeIds.contains(p.cardId)).length;
    final paidCount =
        allPayments.where((p) => _isSettled(p) && activeIds.contains(p.cardId)).length;

    return Scaffold(
      appBar: const PreferredSize(
        preferredSize: Size.fromHeight(2),
        child: SafeArea(child: DataSynchronizationProgressBar()),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => NavigationService.showBottomSheet(
          context: context,
          builder: (context) => const PaymentDueEntryBottomSheet(),
        ),
        child: const Icon(Icons.add),
      ),
      body: cardsAsync.when(
        data: (cards) {
          final activeCards = cards.where((card) => !card.isArchived).toList();
          if (activeCards.isEmpty) {
            return EmptyCreditCardListWidget(context: context, ref: ref);
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Dues',
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bills found in messages',
                      icon: const Icon(Icons.sms_outlined),
                      onPressed: () => NavigationService.navigateTo(
                        context,
                        const DetectedBillsScreen(),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: 0,
                        label: Text('Upcoming · $upcomingCount'),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('Paid · $paidCount'),
                      ),
                    ],
                    selected: {tab},
                    onSelectionChanged:
                        (v) => ref.read(_dueTabProvider.notifier).state = v.first,
                  ),
                ),
              ),
              const DetectedBillsBanner(),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(creditCardProvider);
                    ref.invalidate(bankProvider);
                    ref.invalidate(paymentProvider);
                    await ref.read(billDetectionProvider.notifier).syncNow();
                  },
                  child: tab == 0
                      ? _buildPaymentList(context, ref, activeCards)
                      : _buildPaidList(context, ref, activeCards),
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
                  Text(
                    '${context.l10n.cardsScreenErrorTitle}: $error',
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

  Widget _buildPaymentList(
    BuildContext context,
    WidgetRef ref,
    List<CreditCardModel> activeCards,
  ) {
    final paymentsAsync = ref.watch(paymentProvider);
    final banksAsync = ref.watch(bankProvider);

    // Filter out archived cards
    final activeCardIds = activeCards.map((c) => c.id).toSet();

    return paymentsAsync.when(
      data: (payments) {
        // Only include payments for non-archived cards
        final nonPaidPayments =
            payments
                .where((p) => !p.isPaid && activeCardIds.contains(p.cardId))
                .toList();
        if (nonPaidPayments.isEmpty) {
          return _buildEmptyStateNoPayments(context, ref, activeCards);
        }

        final groupedCards = _groupPaymentsByDueDate(context, nonPaidPayments);

        if (groupedCards.isEmpty) return _buildNoFilteredPayments(context, ref);

        return banksAsync.when(
          data: (banks) {
            return ListView.builder(
              padding: const EdgeInsets.all(16.0),
              itemCount: groupedCards.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _UpcomingSummary(payments: nonPaidPayments);
                }
                final entry = groupedCards.entries.elementAt(index - 1);
                final payments = entry.value;
                final total = payments.fold<double>(
                  0,
                  (sum, p) => sum + p.dueAmount,
                );
                final formatHelper = ref.watch(formatHelperProvider);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateHeader(
                      label: entry.key,
                      total: formatHelper.formatCurrency(
                        total,
                        decimalDigits: 0,
                      ),
                      isOverdue: entry.key == context.l10n.overdue,
                    ),
                    ...payments.map((payment) {
                      final card = activeCards.firstWhere(
                        (c) => c.id == payment.cardId,
                        orElse:
                            () =>
                                throw Exception(context.l10n.invalidCardError),
                      );
                      final bank =
                          banks.where((b) => b.id == card.bankId).firstOrNull;
                      if (bank == null) return const SizedBox.shrink();
                      return DueCard(card: card, bank: bank, payment: payment);
                    }),
                  ],
                );
              },
            );
          },
          loading: () => const Center(child: CreditCardColorDotIndicator()),
          error:
              (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${context.l10n.bankDetailsLoadError}: $error',
                      style: Theme.of(context).textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(bankProvider),
                      child: Text(context.l10n.buttonRetry),
                    ),
                  ],
                ),
              ),
        );
      },
      loading: () => const Center(child: CreditCardColorDotIndicator()),
      error:
          (error, stack) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${context.l10n.paymentLoadError}: $error',
                  style: Theme.of(context).textTheme.bodyLarge,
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
    );
  }

  /// Paid tab: settled payments, newest first, grouped by month.
  Widget _buildPaidList(
    BuildContext context,
    WidgetRef ref,
    List<CreditCardModel> activeCards,
  ) {
    final payments = ref.watch(paymentProvider).valueOrNull ?? const [];
    final banks = ref.watch(bankProvider).valueOrNull ?? const [];
    final formatHelper = ref.watch(formatHelperProvider);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ids = activeCards.map((c) => c.id).toSet();

    DateTime paidOn(PaymentModel p) => p.paymentDate ?? p.dueDate;
    final paid =
        payments.where((p) => _isSettled(p) && ids.contains(p.cardId)).toList()
          ..sort((a, b) => paidOn(b).compareTo(paidOn(a)));

    if (paid.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 96),
          Icon(Icons.history_rounded, size: 48, color: cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Center(child: Text('No payments logged yet', style: text.titleMedium)),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'Payments you mark as paid will show up here.',
              style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      );
    }

    final byMonth = <String, List<PaymentModel>>{};
    for (final p in paid) {
      byMonth.putIfAbsent(DateFormat('MMMM yyyy').format(paidOn(p)), () => []).add(p);
    }
    String money(double v) => formatHelper.formatCurrency(v, decimalDigits: 0);
    double amountOf(PaymentModel p) => p.paidAmount > 0 ? p.paidAmount : p.dueAmount;
    final total = paid.fold<double>(0, (sum, p) => sum + amountOf(p));
    final lateN = paid.where((p) => p.isDelayed).length;
    final onTimePct = ((paid.length - lateN) / paid.length * 100).round();
    final newest = DateFormat('MMM yyyy').format(paidOn(paid.first));
    final oldest = DateFormat('MMM yyyy').format(paidOn(paid.last));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _PaidSummary(
          eyebrow: newest == oldest ? 'Settled in $newest' : 'Settled in $oldest – $newest',
          total: money(total),
          count: paid.length,
          onTimePct: onTimePct,
          late: lateN,
        ),
        for (final entry in byMonth.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: Text(entry.key, style: text.titleSmall)),
                Text(
                  '${entry.value.length} payment${entry.value.length == 1 ? '' : 's'} · '
                  '${money(entry.value.fold<double>(0, (s, p) => s + amountOf(p)))}',
                  style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: cs.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              children: [
                for (var i = 0; i < entry.value.length; i++)
                  Builder(
                    builder: (context) {
                      final p = entry.value[i];
                      final card = activeCards.firstWhere((c) => c.id == p.cardId);
                      final bank = banks.where((b) => b.id == card.bankId).firstOrNull;
                      return Column(
                        children: [
                          if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                          _PaidRow(
                            card: card,
                            bank: bank,
                            payment: p,
                            paidOn: paidOn(p),
                            amount: money(amountOf(p)),
                            onTap: () => NavigationService.showBottomSheet(
                              context: context,
                              builder: (_) => _PaidDetailsSheet(
                                card: card,
                                bank: bank,
                                payment: p,
                                paidOn: paidOn(p),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Text(
            'Tap a payment for details or to mark it unpaid',
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyStateNoPayments(
    BuildContext context,
    WidgetRef ref,
    List<CreditCardModel> cards,
  ) {
    return AllDuesClearWidget(
      cards: cards,
      banks: ref.watch(bankProvider).valueOrNull ?? const [],
      onAddDue:
          () => NavigationService.showBottomSheet(
            context: context,
            builder: (context) => const PaymentDueEntryBottomSheet(),
          ),
    );
  }

  /// Buckets: Overdue, This week, then "Later in <month>" per month.
  Map<String, List<PaymentModel>> _groupPaymentsByDueDate(
    BuildContext context,
    List<PaymentModel> payments,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sorted = [...payments]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final grouped = <String, List<PaymentModel>>{};

    for (final payment in sorted) {
      final dueDate = DateTime(
        payment.dueDate.year,
        payment.dueDate.month,
        payment.dueDate.day,
      );
      final diff = dueDate.differenceInDaysCeil(today);
      final String key;
      if (diff < 0) {
        key = context.l10n.overdue;
      } else if (diff <= 7) {
        key = 'This week';
      } else if (dueDate.year == today.year && dueDate.month == today.month) {
        key = 'Later in ${DateFormat('MMMM').format(dueDate)}';
      } else {
        key = DateFormat('MMMM yyyy').format(dueDate);
      }
      grouped.putIfAbsent(key, () => []).add(payment);
    }
    return grouped;
  }

  Widget _buildNoFilteredPayments(BuildContext context, WidgetRef ref) {
    return NoDataPlaceholderWidget(
      message: context.l10n.dueScreenNoFilterMessage,
      buttonText: context.l10n.clearButton,
      onButtonPressed: () => ref.read(dueFilterProvider.notifier).resetFilter(),
    );
  }
}

/// "To pay" total with an Overdue / This week / Later split bar.
class _UpcomingSummary extends ConsumerWidget {
  const _UpcomingSummary({required this.payments});
  final List<PaymentModel> payments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fmt = ref.watch(formatHelperProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var overdue = 0.0, week = 0.0, later = 0.0;
    for (final p in payments) {
      final d = DateTime(p.dueDate.year, p.dueDate.month, p.dueDate.day)
          .differenceInDaysCeil(today);
      if (d < 0) {
        overdue += p.dueAmount;
      } else if (d <= 7) {
        week += p.dueAmount;
      } else {
        later += p.dueAmount;
      }
    }
    final total = overdue + week + later;
    String m(double v) => fmt.formatCurrency(v, decimalDigits: 0);
    final parts = [
      (overdue, cs.error, 'Overdue', CrossAxisAlignment.start),
      (week, context.status.warning, 'This week', CrossAxisAlignment.center),
      (later, cs.primary, 'Later', CrossAxisAlignment.end),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'To pay · ${payments.length} due${payments.length == 1 ? '' : 's'}',
            style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(m(total), style: text.headlineMedium),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (final (i, x) in parts.where((x) => x.$1 > 0).indexed) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(
                      flex: (x.$1 / total * 1000).round().clamp(6, 1000),
                      child: Container(color: x.$2),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final x in parts)
                Column(
                  crossAxisAlignment: x.$4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: x.$2, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          x.$3,
                          style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(m(x.$1), style: text.labelLarge),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Paid tab header: total settled, count, on-time rate and late count.
class _PaidSummary extends StatelessWidget {
  const _PaidSummary({
    required this.eyebrow,
    required this.total,
    required this.count,
    required this.onTimePct,
    required this.late,
  });
  final String eyebrow, total;
  final int count, onTimePct, late;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ok = context.status.success;
    Widget tile(String value, String label, {Color? color}) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: text.titleMedium?.copyWith(color: color)),
            Text(label, style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(ok.withValues(alpha: 0.24), cs.surfaceContainer),
            cs.surfaceContainer,
          ],
          stops: const [0, 0.7],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eyebrow, style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(total, style: text.displaySmall?.copyWith(fontSize: 40, height: 1.2)),
          const SizedBox(height: 14),
          Row(
            children: [
              tile('$count', 'payments'),
              const SizedBox(width: 8),
              tile('$onTimePct%', 'on time', color: ok),
              const SizedBox(width: 8),
              tile('$late', 'late'),
            ],
          ),
        ],
      ),
    );
  }
}

/// One settled payment: date block, bank logo, card, amount, on-time state.
class _PaidRow extends StatelessWidget {
  const _PaidRow({
    required this.card,
    required this.bank,
    required this.payment,
    required this.paidOn,
    required this.amount,
    required this.onTap,
  });
  final CreditCardModel card;
  final BankModel? bank;
  final PaymentModel payment;
  final DateTime paidOn;
  final String amount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final late = _daysLate(payment);
    final stateColor = late > 0 ? context.status.warning : context.status.success;
    final bankName = (bank?.name ?? '').split(' ').first;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 38,
              child: Column(
                children: [
                  Text('${paidOn.day}', style: text.titleLarge?.copyWith(height: 1.1)),
                  Text(
                    DateFormat('MMM').format(paidOn).toUpperCase(),
                    style: text.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      letterSpacing: 0.8,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            BankLogo(bank: bank, size: 36, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall),
                  Text(
                    '$bankName ••${card.last4Digits}${card.isAutoDebitEnabled ? ' · Auto-debit' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(amount, style: text.titleSmall),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (late == 0) ...[
                      Icon(Icons.check_rounded, size: 12, color: stateColor),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      late == 0 ? 'On time' : '$late day${late == 1 ? '' : 's'} late',
                      style: text.labelSmall?.copyWith(color: stateColor, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

int _daysLate(PaymentModel p) {
  if (!p.isDelayed) return 0;
  final a = p.paymentDate!.toLocal();
  final d = p.dueDate.toLocal();
  return DateTime(a.year, a.month, a.day)
      .difference(DateTime(d.year, d.month, d.day))
      .inDays
      .clamp(1, 9999);
}

/// Tap a paid row: when and how much, plus Mark unpaid.
class _PaidDetailsSheet extends ConsumerWidget {
  const _PaidDetailsSheet({
    required this.card,
    required this.bank,
    required this.payment,
    required this.paidOn,
  });
  final CreditCardModel card;
  final BankModel? bank;
  final PaymentModel payment;
  final DateTime paidOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fmt = ref.watch(formatHelperProvider);
    String m(double v) => fmt.formatCurrency(v, decimalDigits: 0);
    final late = _daysLate(payment);
    final paid = payment.paidAmount > 0 ? payment.paidAmount : payment.dueAmount;
    final remaining = (payment.statementAmount - payment.paidAmount).clamp(0.0, double.infinity);
    Widget tile(String label, String value) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          Text(value, style: text.titleSmall),
        ],
      ),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BankLogo(bank: bank, size: 44, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Payment details', style: text.titleLarge),
                      Text(
                        '${bank?.name ?? ''} ${card.name} ••${card.last4Digits}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  late > 0 ? '${late}d late' : 'On time',
                  kind: late > 0 ? PillKind.soon : PillKind.ok,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(m(paid), style: text.displaySmall?.copyWith(fontSize: 40, height: 1.2)),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 3.1,
              children: [
                tile('Paid on', DateFormat('d MMM yyyy').format(paidOn)),
                tile('Due date', DateFormat('d MMM yyyy').format(payment.dueDate)),
                tile('Statement', m(payment.statementAmount)),
                tile('Remaining', m(remaining)),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final original = payment;
                      final messenger = ScaffoldMessenger.of(context);
                      final notifier = ref.read(paymentProvider.notifier);
                      Navigator.of(context).pop();
                      await notifier.restore(
                        original.copyWith(
                          isPaid: false,
                          paidAmount: 0,
                          dueAmount: original.statementAmount,
                        ),
                      );
                      messenger.showSnackBar(
                        SnackBar(
                          content: const Text('Marked unpaid'),
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () => notifier.restore(original),
                          ),
                        ),
                      );
                    },
                    child: const Text('Mark unpaid'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class DateHeader extends StatelessWidget {
  final String label;
  final String total;
  final bool isOverdue;

  const DateHeader({
    super.key,
    required this.label,
    required this.total,
    this.isOverdue = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              color: isOverdue ? cs.error : cs.onSurface,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(height: 1, color: cs.outlineVariant)),
          const SizedBox(width: 12),
          Text(
            total,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// An upcoming payment as a tonal row: bank tile, card, amount, status, and a
/// one-tap "Log payment".
class DueCard extends ConsumerWidget {
  final CreditCardModel card;
  final BankModel bank;
  final PaymentModel payment;

  const DueCard({
    super.key,
    required this.card,
    required this.bank,
    required this.payment,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formatHelper = ref.watch(formatHelperProvider);
    final days = payment.dueDate.differenceInDaysCeil(DateTime.now());
    final (label, kind) =
        days < 0
            ? ('Overdue ${-days}d', PillKind.overdue)
            : days == 0
            ? (context.l10n.dueToday, PillKind.soon)
            : days == 1
            ? (context.l10n.dueTomorrow, PillKind.soon)
            : ('$days days', days <= 7 ? PillKind.soon : PillKind.neutral);

    return _DueRow(
      card: card,
      bank: bank,
      payment: payment,
      subtitle: DateFormat('d MMM').format(payment.dueDate),
      amount: formatHelper.formatCurrency(payment.dueAmount, decimalDigits: 0),
      pill: StatusPill(label, kind: kind),
      onLog:
          () => NavigationService.showBottomSheet(
            context: context,
            builder:
                (context) => PaymentHistoryBottomSheet(
                  payment: payment,
                  card: card,
                  isAutoDebit: card.isAutoDebitEnabled,
                ),
          ),
    );
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.card,
    required this.bank,
    required this.payment,
    required this.subtitle,
    required this.amount,
    required this.pill,
    this.onLog,
  });

  final CreditCardModel card;
  final BankModel bank;
  final PaymentModel payment;
  final String subtitle, amount;
  final Widget pill;
  final VoidCallback? onLog;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap:
              onLog ??
              () => NavigationService.showBottomSheet(
                context: context,
                builder:
                    (context) => PaymentHistoryBottomSheet(
                      payment: payment,
                      card: card,
                      isAutoDebit: card.isAutoDebitEnabled,
                    ),
              ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: Row(
              children: [
                Semantics(
                  label: '${context.l10n.bankLogo} ${bank.name}',
                  child: BankLogo(bank: bank, size: 44, radius: 12),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium,
                      ),
                      Text(
                        '••${card.last4Digits} · $subtitle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(amount, style: text.titleMedium),
                    const SizedBox(height: 4),
                    pill,
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
