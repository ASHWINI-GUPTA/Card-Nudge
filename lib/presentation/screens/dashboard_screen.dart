import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/data/hive/models/user_model.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:flutter/material.dart';
import '../widgets/wallet_carousel.dart' show walletListModeProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../services/navigation_service.dart';
import '../providers/bank_provider.dart';
import '../providers/bill_detection_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/filter_provider.dart';
import '../providers/format_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/router_provider.dart';
import '../providers/setting_provider.dart';
import '../providers/user_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_graphic_widget.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/credit_card_face.dart';
import '../widgets/dashboard_month_widget.dart';
import '../widgets/data_sync_progress_bar.dart';
import '../widgets/monthly_spend_chart_widget.dart';
import '../widgets/payment_history_bottom_sheet.dart';
import '../widgets/status_pill.dart';
import 'card_card_form_screen.dart';
import 'detected_bills_screen.dart';
import 'emi_calculator_screen.dart';
import 'spend_analysis_screen.dart';

/// Dashboard: "what do I owe, and what should I do next?"
/// Order (docs/redesign, screen 02): hero total, wallet fan, nudges,
/// 3-week ribbon, health, spend, month overview, tools.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardsAsync = ref.watch(creditCardProvider);
    final paymentsAsync = ref.watch(paymentProvider);
    final user = ref.watch(userProvider);

    final body = cardsAsync.when(
      data: (cards) {
        final active = cards.where((c) => !c.isArchived).toList();
        return paymentsAsync.when(
          data: (payments) =>
              _Dashboard(cards: active, payments: payments, user: user),
          loading: () => const Center(child: CreditCardColorDotIndicator()),
          error: (e, _) =>
              Center(child: Text('${context.l10n.paymentLoadError}: $e')),
        );
      },
      loading: () => const Center(child: CreditCardColorDotIndicator()),
      error: (e, _) =>
          Center(child: Text('${context.l10n.cardsScreenErrorTitle}: $e')),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const DataSynchronizationProgressBar(),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _Dashboard extends ConsumerWidget {
  const _Dashboard({
    required this.cards,
    required this.payments,
    required this.user,
  });

  final List<CreditCardModel> cards;
  final List<PaymentModel> payments;
  final UserModel? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = ref.watch(formatHelperProvider);
    final setting = ref.watch(settingsProvider);
    final banks = ref.watch(bankProvider).valueOrNull ?? <BankModel>[];
    BankModel? bankOf(CreditCardModel c) =>
        banks.where((b) => b.id == c.bankId).firstOrNull;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final ids = cards.map((c) => c.id).toSet();
    final unpaid =
        payments.where((p) => !p.isPaid && ids.contains(p.cardId)).toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    int daysUntil(PaymentModel p) => DateTime(
          p.dueDate.year,
          p.dueDate.month,
          p.dueDate.day,
        ).differenceInDaysCeil(today);

    // ---- metrics (same calculations as before) ----
    final threshold = (setting.utilizationAlertThreshold ?? 30) / 100;
    final totalLimit = cards.fold<double>(0, (s, c) => s + c.creditLimit);
    final totalDue = unpaid.fold<double>(0, (s, p) => s + p.dueAmount);
    final utilization = totalLimit == 0 ? 0.0 : totalDue / totalLimit;

    double balanceOf(CreditCardModel c) {
      final due = unpaid
          .where((p) => p.cardId == c.id)
          .fold<double>(0, (s, p) => s + p.dueAmount);
      return due > 0 ? due : (c.currentUtilization > 0 ? c.currentUtilization : 0.0);
    }

    final overUtilized = cards
        .where((c) => c.creditLimit > 0 && balanceOf(c) / c.creditLimit > threshold)
        .length;
    final overdue = unpaid.where((p) => daysUntil(p) < 0).toList();
    final dueSoon = unpaid.where((p) => p.isdueDateInNext7Days).toList();
    final billsToReview = ref.watch(billsToReviewCountProvider);

    final monthlySpends = <Map<String, dynamic>>[];
    for (final month in List.generate(4, (i) => DateTime(now.year, now.month - i, 1))) {
      final amount = payments
          .where((p) => p.dueDate.year == month.year && p.dueDate.month == month.month)
          .fold<double>(0, (s, p) => s + p.statementAmount);
      monthlySpends.add({'date': month, 'amount': amount});
    }
    monthlySpends.sort(
      (a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime),
    );

    void openTab(int index, [CardFilterType? filter, bool carousel = false]) {
      if (filter != null) {
        ref.read(activeCardFilterProvider.notifier).state = filter;
      }
      // "Your wallet" opens the card carousel (it shows the next payment and
      // the Log payment / Add bill actions); the tab itself defaults to List.
      if (carousel) ref.read(walletListModeProvider.notifier).state = false;
      ref.read(homeTabIndexProvider.notifier).state = index;
    }

    void openPayment(PaymentModel p) {
      final card = cards.where((c) => c.id == p.cardId).firstOrNull;
      if (card == null) return;
      NavigationService.showBottomSheet(
        context: context,
        builder: (_) => PaymentHistoryBottomSheet(
          payment: p,
          card: card,
          isAutoDebit: card.isAutoDebitEnabled,
        ),
      );
    }

    // Cards ordered by their most urgent unpaid payment.
    final order = <CreditCardModel>[];
    for (final p in unpaid) {
      final c = cards.where((x) => x.id == p.cardId).firstOrNull;
      if (c != null && !order.any((x) => x.id == c.id)) order.add(c);
    }
    // Cards with nothing due follow, so the wallet always shows your cards.
    final dueOrder = order.length;
    for (final c in cards) {
      if (!order.any((x) => x.id == c.id)) order.add(c);
    }

    // ---- nudges ----
    final nudges = <Widget>[];
    if (overdue.isNotEmpty) {
      final p = overdue.first;
      final card = cards.where((c) => c.id == p.cardId).firstOrNull;
      nudges.add(
        _NudgeCard(
          kind: _NudgeKind.error,
          icon: Icons.warning_amber_rounded,
          kicker: 'Overdue ${-daysUntil(p)} days',
          title:
              '${card?.name ?? ''} — ${fmt.formatCurrency(p.dueAmount, decimalDigits: 0)} is waiting',
          action: context.l10n.logPaymentButton,
          onTap: () => openPayment(p),
        ),
      );
    }
    if (billsToReview > 0) {
      nudges.add(
        _NudgeCard(
          kind: _NudgeKind.tertiary,
          icon: Icons.sms_outlined,
          kicker: 'Found in SMS',
          title: billsToReview == 1
              ? '1 bill is waiting for review'
              : '$billsToReview bills are waiting for review',
          action: 'Review',
          onTap: () => NavigationService.navigateTo(
            context,
            const DetectedBillsScreen(),
          ),
        ),
      );
    }
    if (dueSoon.isNotEmpty && overdue.isEmpty) {
      nudges.add(
        _NudgeCard(
          kind: _NudgeKind.warning,
          icon: Icons.calendar_today_rounded,
          kicker: 'Due soon',
          title: context.l10n.dueSoonCards(dueSoon.length),
          action: 'See dues',
          onTap: () => openTab(2),
        ),
      );
    }
    if (overUtilized > 0) {
      nudges.add(
        _NudgeCard(
          kind: _NudgeKind.warning,
          icon: Icons.verified_user_outlined,
          kicker: 'High usage',
          title: context.l10n.overUtilizedCards(
            overUtilized,
            (setting.utilizationAlertThreshold ?? 30).toStringAsFixed(0),
          ),
          action: 'See cards',
          onTap: () => openTab(1, CardFilterType.overutilized),
        ),
      );
    }

    final shares = <({Color color, double value, String label})>[];
    for (final c in order.take(dueOrder)) {
      final v = unpaid
          .where((p) => p.cardId == c.id)
          .fold<double>(0, (s, p) => s + p.dueAmount);
      if (v > 0) {
        shares.add((
          color: bankColorOf(bankOf(c)),
          value: v,
          label: bankOf(c)?.name.split(' ').first ?? c.name,
        ));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        _Header(user: user, alerts: billsToReview),
        const SizedBox(height: 20),
        if (cards.isEmpty)
          _FirstCardPrompt(user: user)
        else if (unpaid.isEmpty)
          const _AllClear()
        else ...[
          _OweHero(
            total: fmt.formatCurrency(totalDue, decimalDigits: 0),
            overdue: overdue.length,
            soon: dueSoon.length,
            cards: cards.length,
            limit: fmt.formatCurrency(
              cards.fold<double>(0, (a, c) => a + c.creditLimit),
              decimalDigits: 0,
            ),
            shares: shares,
          ),
          _SectionTitle(
            'Your wallet',
            action: 'Open',
            onAction: () => openTab(1, CardFilterType.all, true),
          ),
          _WalletFan(
            cards: order.take(3).toList(),
            bankOf: bankOf,
            labelOf: (c) {
              final p = unpaid.where((x) => x.cardId == c.id).firstOrNull;
              if (p == null) return (null, DueUrgency.none);
              final d = daysUntil(p);
              return d < 0
                  ? ('Overdue ${-d}d', DueUrgency.overdue)
                  : d == 0
                      ? (context.l10n.dueToday, DueUrgency.soon)
                      : ('$d days', d <= 7 ? DueUrgency.soon : DueUrgency.ok);
            },
            billingOf: (c) {
              final p = unpaid
                  .where((x) => x.cardId == c.id)
                  .fold<PaymentModel?>(
                    null,
                    (a, x) => a == null || x.dueDate.isBefore(a.dueDate) ? x : a,
                  );
              final start = c.billingDate;
              final end = p?.dueDate ?? c.dueDate;
              final span = end.difference(start).inHours;
              final late = p != null && daysUntil(p) < 0;
              return CardBilling(
                statement: DateFormat('d MMM').format(start),
                due: DateFormat('d MMM').format(end),
                amount: p == null
                    ? null
                    : fmt.formatCurrency(p.dueAmount, decimalDigits: 0),
                state: cycleStateOf(
                  statement: start,
                  payments: payments.where((x) => x.cardId == c.id),
                ),
                cycle: late || span <= 0
                    ? (late ? 1.0 : 0.0)
                    : (DateTime.now().difference(start).inHours / span)
                        .clamp(0.0, 1.0),
              );
            },
            onTap: () => openTab(1, CardFilterType.all, true),
          ),
          if (nudges.isNotEmpty) ...[
            _SectionTitle('Needs a nudge', trailing: '${nudges.length} things'),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: nudges.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => nudges[i],
              ),
            ),
          ],
          const _SectionTitle('Next 3 weeks'),
          _DateRibbon(
            unpaid: unpaid,
            cards: cards,
            bankOf: bankOf,
            today: today,
            onTap: openPayment,
          ),
        ],
        if (cards.isNotEmpty) ...[
          const _SectionTitle('Health check'),
          _HealthBento(
            utilization: utilization,
            totalLimit: totalLimit,
            totalDue: totalDue,
            threshold: threshold,
            overUtilized: overUtilized,
            dueThisWeek: dueSoon.fold<double>(0, (s, p) => s + p.dueAmount),
            fmt: fmt,
            onTap: () => openTab(
              1,
              overUtilized > 0 ? CardFilterType.overutilized : CardFilterType.all,
            ),
          ),
        ],
        _SectionTitle(context.l10n.spendOverview),
        MonthlySpendingChartWidget(data: monthlySpends),
        _SectionTitle(context.l10n.monthlyOverview),
        DashboardMonthWidget(data: payments),
        const _SectionTitle('Tools'),
        const _Tools(),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.alerts});
  final UserModel? user;
  final int alerts;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hour = DateTime.now().hour;
    final greeting = hour >= 5 && hour < 12
        ? context.l10n.morningGreeting
        : hour >= 12 && hour < 17
            ? context.l10n.afternoonGreeting
            : hour >= 17 && hour < 21
                ? context.l10n.eveningGreeting
                : context.l10n.nightGreeting;
    final name = user?.firstName ?? '';
    return Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: c.primaryContainer,
          backgroundImage:
              user?.avatarLink != null ? NetworkImage(user!.avatarLink!) : null,
          child: user?.avatarLink == null
              ? Text(
                  (name.isNotEmpty ? name[0] : 'U').toUpperCase(),
                  style: context.text.titleMedium?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                )
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('EEE, d MMM').format(DateTime.now()),
                style: context.text.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
              Text(
                name.isEmpty ? greeting : '$greeting, $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleMedium,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Bills found in messages',
          onPressed: () => NavigationService.navigateTo(
            context,
            const DetectedBillsScreen(),
          ),
          icon: Badge(
            isLabelVisible: alerts > 0,
            label: Text('$alerts'),
            child: const Icon(Icons.notifications_outlined),
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.action, this.onAction, this.trailing});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: Text(title, style: context.text.titleLarge)),
          if (action != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Text(
                  '$action ›',
                  style: context.text.labelLarge?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
              ),
            ),
          if (trailing != null)
            Text(
              trailing!,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _OweHero extends StatelessWidget {
  const _OweHero({
    required this.total,
    required this.overdue,
    required this.soon,
    required this.cards,
    required this.limit,
    required this.shares,
  });
  final String limit;
  final String total;
  final int overdue, soon, cards;
  final List<({Color color, double value, String label})> shares;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'You owe this cycle',
          style: context.text.labelLarge?.copyWith(color: c.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(total, style: context.text.displayMedium),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (overdue > 0) StatusPill('$overdue overdue', kind: PillKind.overdue),
            if (soon > 0) StatusPill('$soon due this week', kind: PillKind.soon),
            StatusPill(
              '$cards ${cards == 1 ? 'card' : 'cards'} · $limit limit',
            ),
          ],
        ),
        if (shares.isNotEmpty) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (var i = 0; i < shares.length; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      flex: (shares[i].value).round().clamp(1, 1 << 30),
                      child: Container(color: shares[i].color),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final s in shares)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: s.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      s.label,
                      style: context.text.labelSmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AllClear extends StatelessWidget {
  const _AllClear();

  @override
  Widget build(BuildContext context) {
    final s = context.status;
    return Card(
      color: s.successContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const AppGraphicWidget(
              type: CardNudgeGraphicType.duesPaidCelebration,
              width: 72,
              height: 72,
              borderRadius: 16,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All caught up! 🎉',
                    style: context.text.titleLarge?.copyWith(
                      color: s.onSuccessContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'No pending payment dues across all your cards.',
                    style: context.text.bodyMedium?.copyWith(
                      color: s.onSuccessContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FirstCardPrompt extends StatelessWidget {
  const _FirstCardPrompt({required this.user});
  final UserModel? user;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Card(
      color: c.primaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const AppGraphicWidget(
              type: CardNudgeGraphicType.emptyCards,
              width: 76,
              height: 76,
              borderRadius: 16,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Track your first card',
                    style: context.text.titleMedium?.copyWith(
                      color: c.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Never miss a due date again',
                    style: context.text.bodySmall?.copyWith(
                      color: c.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: user == null
                        ? null
                        : () => NavigationService.navigateTo(
                              context,
                              CreditCardFormScreen(user: user!),
                            ),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(context.l10n.buttonAddCard),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Up to three cards fanned like a hand: the most urgent one in front with
/// its full face, the others peeking out above it as one-line strips.
/// Motion (from the mock): the cards slide out of the stack on first show,
/// and spread a little more while pressed.
class _WalletFan extends StatefulWidget {
  const _WalletFan({
    required this.cards,
    required this.bankOf,
    required this.labelOf,
    required this.billingOf,
    required this.onTap,
  });
  final CardBilling? Function(CreditCardModel) billingOf;
  final List<CreditCardModel> cards;
  final BankModel? Function(CreditCardModel) bankOf;
  final (String?, DueUrgency) Function(CreditCardModel) labelOf;
  final VoidCallback onTap;

  @override
  State<_WalletFan> createState() => _WalletFanState();
}

class _WalletFanState extends State<_WalletFan> {
  bool _open = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _open = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final faceHeight = CreditCardFace.heightFor(
      MediaQuery.sizeOf(context).width - 32,
    );
    const step = 38.0;
    const curve = Cubic(0.2, 0.9, 0.2, 1);
    final cards = widget.cards;
    final n = cards.length;
    if (n == 0) return const SizedBox.shrink();
    final frontTop = step * (n - 1);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: CreditCardFace.maxWidth),
          height: faceHeight + frontTop,
          child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = n - 1; i >= 0; i--)
              AnimatedPositioned(
                duration: Duration(milliseconds: 500 + 90 * i),
                curve: curve,
                top: !_open
                    ? frontTop
                    : step * (n - 1 - i) - (_pressed ? 8.0 * i : 0),
                left: 14.0 * i,
                right: 14.0 * i,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: _open || i == 0 ? 1 : 0,
                  child: IgnorePointer(
                    child: Builder(
                      builder: (context) {
                        final (label, urgency) = widget.labelOf(cards[i]);
                        return CreditCardFace(
                          card: cards[i],
                          bank: widget.bankOf(cards[i]),
                          height: i == 0 ? faceHeight : faceHeight - 20,
                          pillLabel: label,
                          urgency: urgency,
                          peek: i != 0,
                          billing: i == 0 ? widget.billingOf(cards[i]) : null,
                          autoDebit: i == 0 && cards[i].isAutoDebitEnabled,
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
          ),
        ),
      ),
    );
  }
}

enum _NudgeKind { error, tertiary, warning }

class _NudgeCard extends StatelessWidget {
  const _NudgeCard({
    required this.kind,
    required this.icon,
    required this.kicker,
    required this.title,
    required this.action,
    required this.onTap,
  });
  final _NudgeKind kind;
  final IconData icon;
  final String kicker, title, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, s = context.status;
    final (bg, fg, btnBg, btnFg) = switch (kind) {
      _NudgeKind.error => (c.errorContainer, c.onErrorContainer, c.onErrorContainer, c.errorContainer),
      _NudgeKind.tertiary => (c.tertiaryContainer, c.onTertiaryContainer, c.onTertiaryContainer, c.tertiaryContainer),
      _NudgeKind.warning => (s.warningContainer, s.onWarningContainer, s.onWarningContainer, s.warningContainer),
    };
    return SizedBox(
      width: 252,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        kicker,
                        style: context.text.labelMedium?.copyWith(color: fg),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  decoration: BoxDecoration(
                    color: btnBg.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    action,
                    style: context.text.labelLarge?.copyWith(color: btnFg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateRibbon extends StatelessWidget {
  const _DateRibbon({
    required this.unpaid,
    required this.cards,
    required this.bankOf,
    required this.today,
    required this.onTap,
  });
  final List<PaymentModel> unpaid;
  final List<CreditCardModel> cards;
  final BankModel? Function(CreditCardModel) bankOf;
  final DateTime today;
  final void Function(PaymentModel) onTap;

  static String _short(double v) => v >= 100000
      ? '${(v / 100000).toStringAsFixed(v % 100000 == 0 ? 0 : 1)}L'
      : '${(v / 1000).round()}k';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = today.subtract(const Duration(days: 2));
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 23,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final day = first.add(Duration(days: i));
          final due = unpaid.where((p) {
            final d = p.dueDate.toLocal();
            return d.year == day.year && d.month == day.month && d.day == day.day;
          }).toList();
          final isToday = day == today;
          final amount = due.fold<double>(0, (s, p) => s + p.dueAmount);
          final card = due.isEmpty
              ? null
              : cards.where((x) => x.id == due.first.cardId).firstOrNull;
          final color = card == null ? null : bankColorOf(bankOf(card));
          return SizedBox(
            width: 52,
            child: Material(
              color: isToday ? c.primary : c.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: due.isEmpty ? null : () => onTap(due.first),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      isToday ? 'TODAY' : DateFormat('E').format(day).substring(0, 1),
                      style: context.text.labelSmall?.copyWith(
                        fontSize: 10,
                        color: isToday ? c.onPrimary : c.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${day.day}',
                      style: context.text.titleLarge?.copyWith(
                        color: isToday ? c.onPrimary : c.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (color != null)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _short(amount),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HealthBento extends StatelessWidget {
  const _HealthBento({
    required this.utilization,
    required this.totalLimit,
    required this.totalDue,
    required this.threshold,
    required this.overUtilized,
    required this.dueThisWeek,
    required this.fmt,
    required this.onTap,
  });
  final double utilization, totalLimit, totalDue, threshold, dueThisWeek;
  final int overUtilized;
  final FormatHelper fmt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, s = context.status;
    final (label, kind, color) = overUtilized > 0 || utilization > 0.5
        ? ('High', PillKind.overdue, c.error)
        : utilization > 0.3
            ? ('Moderate', PillKind.soon, s.warning)
            : ('Good', PillKind.ok, s.success);
    final pct = utilization < 0.01 && utilization > 0
        ? '<1%'
        : '${(utilization * 100).round()}%';
    final toPay = totalDue - threshold * totalLimit;
    final available = (totalLimit - totalDue).clamp(0.0, double.infinity);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 11,
            child: Material(
              color: c.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          context.l10n.utilization,
                          style: context.text.labelMedium?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: 104,
                        height: 104,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: utilization.clamp(0.0, 1.0),
                              strokeWidth: 11,
                              strokeCap: StrokeCap.round,
                              color: color,
                              backgroundColor: c.surfaceContainerHighest,
                            ),
                            Center(
                              child: Text(
                                pct,
                                style: context.text.headlineSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      StatusPill(label, kind: kind),
                      if (toPay > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Pay ${fmt.formatCurrency(toPay, decimalDigits: 0)} to get under ${(threshold * 100).round()}%',
                          textAlign: TextAlign.center,
                          style: context.text.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 10,
            child: Column(
              children: [
                Expanded(
                  child: _MiniMetric(
                    label: 'Available credit',
                    value: fmt.formatCurrency(available, decimalDigits: 0),
                    progress: totalLimit == 0 ? 0 : 1 - available / totalLimit,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _MiniMetric(
                    label: 'Due this week',
                    value: fmt.formatCurrency(dueThisWeek, decimalDigits: 0),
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

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value, this.progress});
  final String label, value;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: context.text.labelMedium?.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: context.text.headlineSmall),
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: progress!.clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: c.surfaceContainerHighest,
            ),
          ],
        ],
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools();

  @override
  Widget build(BuildContext context) {
    final tools = <(IconData, String, VoidCallback)>[
      (Icons.calculate_outlined, 'EMI calculator',
          () => NavigationService.navigateTo(context, const EmiCalculatorScreen())),
      (Icons.bar_chart_rounded, context.l10n.spendAnalysisTitle,
          () => NavigationService.navigateTo(context, const SpendAnalysisScreen())),
      (Icons.sms_outlined, 'Bill inbox',
          () => NavigationService.navigateTo(context, const DetectedBillsScreen())),
    ];
    final c = context.colors;
    return IntrinsicHeight(
      child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < tools.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: c.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: tools[i].$3,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c.secondaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          tools[i].$1,
                          size: 20,
                          color: c.onSecondaryContainer,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        tools[i].$2,
                        maxLines: 2,
                        style: context.text.labelLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
    );
  }
}
