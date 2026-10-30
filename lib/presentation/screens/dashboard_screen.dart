import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:card_nudge/helper/string_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/payment_model.dart';
import '../../data/hive/models/user_model.dart';
import '../providers/bank_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/filter_provider.dart';
import '../providers/format_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/router_provider.dart';
import '../providers/setting_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/dashboard_compact_metric_tile.dart';
import '../widgets/dashboard_notification_alert_card.dart';
import '../widgets/dashboard_month_widget.dart';
import '../widgets/monthly_spend_chart_widget.dart';
import '../widgets/data_sync_progress_bar.dart';
import '../widgets/payment_due_entry_bottom_sheet.dart';
import '../widgets/payment_history_bottom_sheet.dart';

import '../../services/navigation_service.dart';
import 'card_card_form_screen.dart';
import 'emi_calculator_screen.dart';
import 'spend_analysis_screen.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cardsAsync = ref.watch(creditCardProvider);
    final paymentsAsync = ref.watch(paymentProvider);
    final user = ref.watch(userProvider);
    final hour = DateTime.now().hour;
    String greeting;
    String emoji;
    if (hour >= 5 && hour < 12) {
      greeting = context.l10n.morningGreeting;
      emoji = '🌅';
    } else if (hour >= 12 && hour < 17) {
      greeting = context.l10n.afternoonGreeting;
      emoji = '🌞';
    } else if (hour >= 17 && hour < 21) {
      greeting = context.l10n.eveningGreeting;
      emoji = '🌇';
    } else {
      greeting = context.l10n.nightGreeting;
      emoji = '🌙';
    }
    final username = user?.firstName ?? '';

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 52,
        leading: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: user?.avatarLink != null
              ? CircleAvatar(
                  radius: 17,
                  backgroundImage: NetworkImage(user!.avatarLink!),
                  backgroundColor: theme.colorScheme.primaryContainer,
                )
              : CircleAvatar(
                  radius: 17,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    (username.isNotEmpty ? username[0] : 'U').toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onPrimaryContainer,
                      fontSize: 14,
                    ),
                  ),
                ),
        ),
        title: RichText(
          text: TextSpan(
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w500,
            ),
            children: [
              TextSpan(text: '$greeting $emoji '),
              if (username.isNotEmpty)
                TextSpan(
                  text: username,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              const TextSpan(text: '!'),
            ],
          ),
        ),
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              Icons.calculate_outlined,
              color: theme.colorScheme.primary,
            ),
            tooltip: 'EMI Calculator',
            onPressed: () => NavigationService.navigateTo(
              context,
              const EmiCalculatorScreen(),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: DataSynchronizationProgressBar(),
        ),
      ),
      body: cardsAsync.when(
        data: (cards) {
          final activeCards = cards.where((card) => !card.isArchived).toList();

          return paymentsAsync.when(
            data: (payments) => _buildDashboard(
              context,
              ref,
              activeCards,
              payments,
              user,
            ),
            loading: () => const Center(child: CreditCardColorDotIndicator()),
            error: (error, stack) => Center(
              child: Text(
                '${context.l10n.paymentLoadError}: $error',
                style: theme.textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ),
          );
        },
        loading: () => const Center(child: CreditCardColorDotIndicator()),
        error: (error, stack) => Center(
          child: Text(
            '${context.l10n.cardsScreenErrorTitle}: $error',
            style: theme.textTheme.bodyLarge,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _buildDashboard(
    BuildContext context,
    WidgetRef ref,
    List<CreditCardModel> cards,
    List<PaymentModel> payments,
    UserModel? user,
  ) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final activeCardIds = cards.map((c) => c.id).toSet();

    final nonPaidPayments = payments
        .where((p) => !p.isPaid && activeCardIds.contains(p.cardId))
        .toList();

    final setting = ref.watch(settingsProvider);
    final utilizationThreshold =
        (setting.utilizationAlertThreshold ?? 30) / 100;

    // Calculate metrics
    final totalCreditLimit = cards.fold<double>(
      0,
      (sum, card) => sum + (card.creditLimit),
    );
    final totalDue = nonPaidPayments.fold<double>(
      0,
      (sum, payment) => sum + payment.dueAmount,
    );
    final double utilization =
        totalCreditLimit == 0 ? 0.0 : totalDue / totalCreditLimit;

    // Calculate overutilized cards
    final cardUtilization = <String, double>{};
    for (var card in cards) {
      final cardPayments =
          nonPaidPayments.where((p) => p.cardId == card.id).toList();
      final cardDue = cardPayments.fold<double>(
        0,
        (sum, p) => sum + p.dueAmount,
      );
      final cardLimit = card.creditLimit;
      final cardBalance = cardDue > 0
          ? cardDue
          : (card.currentUtilization > 0 ? card.currentUtilization : 0.0);
      cardUtilization[card.id] = cardLimit > 0 ? cardBalance / cardLimit : 0.0;
    }
    final overUtilizedCards =
        cardUtilization.values.where((u) => u > utilizationThreshold).length;

    // Calculate due-soon payments (within 7 days)
    final dueSoonCount =
        nonPaidPayments.where((p) => p.isdueDateInNext7Days).length;

    // Generate alerts with navigation tap callbacks
    final alerts = <Map<String, dynamic>>[];
    if (overUtilizedCards > 0) {
      alerts.add({
        'text': context.l10n.overUtilizedCards(
          overUtilizedCards,
          (setting.utilizationAlertThreshold ?? 30).toStringAsFixed(0),
        ),
        'icon': Icons.warning_amber_rounded,
        'color': theme.colorScheme.error,
        'onTap': () {
          ref.read(activeCardFilterProvider.notifier).state =
              CardFilterType.overutilized;
          ref.read(homeTabIndexProvider.notifier).state = 1;
        },
      });
    }

    if (dueSoonCount > 0) {
      alerts.add({
        'text': context.l10n.dueSoonCards(dueSoonCount),
        'icon': Icons.calendar_today_rounded,
        'color': const Color(0xFFFF8F00),
        'onTap': () => ref.read(homeTabIndexProvider.notifier).state = 2,
      });
    }

    // Monthly spend data for SpendChartWidget
    final monthlySpends = <Map<String, dynamic>>[];
    final months = List.generate(
      4,
      (i) => DateTime(now.year, now.month - i, 1),
    );
    for (var month in months) {
      final monthPayments = payments
          .where(
            (p) =>
                p.dueDate.year == month.year && p.dueDate.month == month.month,
          )
          .toList();
      final amount = monthPayments.fold<double>(
        0,
        (sum, p) => sum + p.statementAmount,
      );
      monthlySpends.add({
        'date': month,
        'amount': amount,
      });
    }

    monthlySpends.sort(
      (a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime),
    );

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // 1. Next Due Hero Card / Celebration state
        _buildHeroSection(context, ref, cards, nonPaidPayments, user),
        const SizedBox(height: 20),

        // 2. Quick Actions Row
        _buildQuickActions(context, ref, user),
        const SizedBox(height: 22),

        // 3. Alerts (if any)
        if (alerts.isNotEmpty) ..._buildAlert(context, alerts),

        // 4. Quick Insights (Compact 2x2 Grid)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.l10n.quickInsights,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            InkWell(
              onTap: () {
                ref.read(activeCardFilterProvider.notifier).state =
                    CardFilterType.all;
                ref.read(homeTabIndexProvider.notifier).state = 1;
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  '${cards.length} Card${cards.length == 1 ? '' : 's'}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildCompactMetricGrid(
          context,
          ref,
          totalCreditLimit,
          totalDue,
          utilization,
          overUtilizedCards,
        ),
        const SizedBox(height: 24),

        // 5. Spend Chart
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.l10n.spendOverview,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        MonthlySpendingChartWidget(data: monthlySpends),
        const SizedBox(height: 24),

        // 6. Monthly Overview
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.l10n.monthlyOverview,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DashboardMonthWidget(data: payments),
        const SizedBox(height: 24),
      ],
    );
  }

  /// 1. Hero Card: displays the soonest upcoming payment or a celebration state
  Widget _buildHeroSection(
    BuildContext context,
    WidgetRef ref,
    List<CreditCardModel> cards,
    List<PaymentModel> unpaidPayments,
    UserModel? user,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Case A: No cards added yet
    if (cards.isEmpty) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.credit_card_rounded,
                      color: theme.colorScheme.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Track Your First Card',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Never miss a due date again',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  if (user != null) {
                    NavigationService.navigateTo(
                      context,
                      CreditCardFormScreen(user: user),
                    );
                  }
                },
                icon: const Icon(Icons.add, size: 18),
                label: Text(context.l10n.buttonAddCard),
              ),
            ],
          ),
        ),
      );
    }

    // Case B: All dues paid! Celebration state
    if (unpaidPayments.isEmpty) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: const Color(0xFF43A047).withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        color: const Color(0xFF43A047).withValues(alpha: isDark ? 0.15 : 0.08),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF43A047).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF43A047),
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All caught up! 🎉',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFF81C784)
                            : const Color(0xFF2E7D32),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'No pending payment dues across all your cards.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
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

    // Case C: Unpaid dues exist — Show the Next Due Hero Card
    final sortedUnpaid = List<PaymentModel>.from(unpaidPayments)
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final nextDuePayment = sortedUnpaid.first;
    final nextDueCard = cards
        .where((c) => c.id == nextDuePayment.cardId)
        .firstOrNull;
    final banks = ref.watch(bankProvider).valueOrNull ?? [];
    final nextDueBank = nextDueCard != null
        ? banks.where((b) => b.id == nextDueCard.bankId).firstOrNull
        : null;

    final formatHelper = ref.watch(formatHelperProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(
      nextDuePayment.dueDate.year,
      nextDuePayment.dueDate.month,
      nextDuePayment.dueDate.day,
    );
    final daysDiff = dueDay.differenceInDaysCeil(today);

    String statusBadge;
    Color badgeBg;
    Color badgeFg;
    if (daysDiff < 0) {
      statusBadge = context.l10n.overdueByDays(-daysDiff);
      badgeBg = theme.colorScheme.errorContainer;
      badgeFg = theme.colorScheme.onErrorContainer;
    } else if (daysDiff == 0) {
      statusBadge = context.l10n.dueToday;
      badgeBg = const Color(0xFFFFE082);
      badgeFg = const Color(0xFF5D4037);
    } else if (daysDiff == 1) {
      statusBadge = context.l10n.dueTomorrow;
      badgeBg = const Color(0xFFFFECB3);
      badgeFg = const Color(0xFF5D4037);
    } else {
      statusBadge = context.l10n.dueInDays(daysDiff);
      badgeBg = theme.colorScheme.primaryContainer;
      badgeFg = theme.colorScheme.onPrimaryContainer;
    }

    final bankHex = nextDueBank?.colorHex?.replaceFirst('#', '') ?? '1A237E';
    final bankColor = Color(int.tryParse('FF$bankHex', radix: 16) ?? 0xFF1A237E);

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [bankColor, const Color(0xFF1E1E1E)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: Header label + Status badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.schedule_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'NEXT DUE',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white70,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusBadge,
                    style: TextStyle(
                      color: badgeFg,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Card name & number
            if (nextDueCard != null)
              Row(
                children: [
                  if (nextDueBank?.logoPath != null) ...[
                    SvgPicture.asset(
                      nextDueBank!.logoPath!,
                      width: 22,
                      height: 22,
                      placeholderBuilder: (_) => const Icon(
                        Icons.account_balance,
                        size: 22,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      '${nextDueCard.name} • ${obfuscateCardNumber(nextDueCard.last4Digits, nextDueCard.cardType)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),

            // Amount and Pay Action Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.totalDue.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatHelper.formatCurrency(
                        nextDuePayment.dueAmount,
                        decimalDigits: 2,
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
                if (nextDueCard != null)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black87,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 2,
                    ),
                    onPressed: () => NavigationService.showBottomSheet(
                      context: context,
                      builder: (bottomSheetContext) =>
                          PaymentHistoryBottomSheet(
                        payment: nextDuePayment,
                        card: nextDueCard,
                        isAutoDebit: nextDueCard.isAutoDebitEnabled,
                      ),
                    ),
                    icon: const Icon(Icons.payment_rounded, size: 18),
                    label: Text(
                      context.l10n.logPaymentButton,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),

            // Bottom link for additional dues
            if (sortedUnpaid.length > 1) ...[
              const SizedBox(height: 14),
              Divider(
                color: Colors.white.withValues(alpha: 0.15),
                height: 1,
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () =>
                    ref.read(homeTabIndexProvider.notifier).state = 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '+ ${sortedUnpaid.length - 1} more upcoming payment${sortedUnpaid.length - 1 == 1 ? '' : 's'}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const Row(
                        children: [
                          Text(
                            'View All',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.white70,
                            size: 12,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 2. Quick Actions Row
  Widget _buildQuickActions(
    BuildContext context,
    WidgetRef ref,
    UserModel? user,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final actions = [
      (
        label: context.l10n.buttonAddCard,
        icon: Icons.add_card_rounded,
        color: theme.colorScheme.primary,
        onTap: () {
          if (user != null) {
            NavigationService.navigateTo(
              context,
              CreditCardFormScreen(user: user),
            );
          }
        },
      ),
      (
        label: context.l10n.addPaymentButton,
        icon: Icons.receipt_long_rounded,
        color: const Color(0xFF00897B),
        onTap: () {
          NavigationService.showBottomSheet(
            context: context,
            builder: (context) => const PaymentDueEntryBottomSheet(),
          );
        },
      ),
      (
        label: 'EMI Calculator',
        icon: Icons.calculate_outlined,
        color: const Color(0xFF7E57C2),
        onTap: () {
          NavigationService.navigateTo(context, const EmiCalculatorScreen());
        },
      ),
      (
        label: context.l10n.spendAnalysisTitle,
        icon: Icons.insights_rounded,
        color: const Color(0xFFE65100),
        onTap: () {
          NavigationService.navigateTo(context, const SpendAnalysisScreen());
        },
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: actions.map((act) {
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Material(
              color: act.color.withValues(alpha: isDark ? 0.15 : 0.08),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: act.onTap,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: act.color.withValues(alpha: isDark ? 0.3 : 0.2),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(act.icon, size: 18, color: act.color),
                      const SizedBox(width: 8),
                      Text(
                        act.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// 3. Compact 2x2 Metric Grid
  Widget _buildCompactMetricGrid(
    BuildContext context,
    WidgetRef ref,
    double totalCreditLimit,
    double totalDue,
    double utilization,
    int overUtilizedCards,
  ) {
    final theme = Theme.of(context);
    final formatHelper = ref.watch(formatHelperProvider);

    // Compute Health Status
    final String healthTitle;
    final String healthValue;
    final String healthSubtitle;
    final Color healthColor;
    final IconData healthIcon;

    if (overUtilizedCards > 0) {
      healthTitle = context.l10n.overUtilization;
      healthValue =
          '$overUtilizedCards Card${overUtilizedCards == 1 ? '' : 's'}';
      healthSubtitle = 'Above threshold';
      healthColor = theme.colorScheme.error;
      healthIcon = Icons.warning_amber_rounded;
    } else if (utilization <= 0.30) {
      healthTitle = 'Credit Health';
      healthValue = 'Good';
      healthSubtitle = '< 30% ratio';
      healthColor = const Color(0xFF43A047);
      healthIcon = Icons.health_and_safety_outlined;
    } else if (utilization <= 0.50) {
      healthTitle = 'Credit Health';
      healthValue = 'Moderate';
      healthSubtitle = '30% - 50%';
      healthColor = const Color(0xFFFFB300);
      healthIcon = Icons.shield_outlined;
    } else {
      healthTitle = 'Credit Health';
      healthValue = 'High';
      healthSubtitle = '> 50% limit';
      healthColor = theme.colorScheme.error;
      healthIcon = Icons.warning_amber_rounded;
    }

    final utilizationStr = utilization < 0.01 && utilization > 0
        ? '< 1%'
        : '${(utilization * 100).toStringAsFixed(0)}%';

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.30,
      children: [
        // Tile 1: Total Credit Limit
        DashboardCompactMetricTile(
          title: context.l10n.totalCreditLimit,
          value: formatHelper.formatCurrency(totalCreditLimit),
          icon: Icons.credit_card,
          color: theme.colorScheme.primary,
          onTap: () {
            ref.read(activeCardFilterProvider.notifier).state =
                CardFilterType.all;
            ref.read(homeTabIndexProvider.notifier).state = 1;
          },
        ),

        // Tile 2: Total Due
        DashboardCompactMetricTile(
          title: context.l10n.totalDue,
          value: totalDue > 0
              ? formatHelper.formatCurrency(totalDue)
              : 'No Dues',
          subtitle: totalDue == 0 ? 'All clear' : null,
          icon: Icons.account_balance_wallet_outlined,
          color: totalDue > 0
              ? theme.colorScheme.error
              : const Color(0xFF43A047),
          onTap: () => ref.read(homeTabIndexProvider.notifier).state = 2,
        ),

        // Tile 3: Utilization
        DashboardCompactMetricTile(
          title: context.l10n.utilization,
          value: utilizationStr,
          subtitle: totalCreditLimit > 0
              ? 'of total limit'
              : null,
          icon: Icons.pie_chart_outline,
          color: theme.colorScheme.secondary,
        ),

        // Tile 4: Credit Health or Overutilized Cards
        DashboardCompactMetricTile(
          title: healthTitle,
          value: healthValue,
          subtitle: healthSubtitle,
          icon: healthIcon,
          color: healthColor,
          onTap: () {
            if (overUtilizedCards > 0) {
              ref.read(activeCardFilterProvider.notifier).state =
                  CardFilterType.overutilized;
            } else {
              ref.read(activeCardFilterProvider.notifier).state =
                  CardFilterType.all;
            }
            ref.read(homeTabIndexProvider.notifier).state = 1;
          },
        ),
      ],
    );
  }

  /// 4. Alerts
  List<Widget> _buildAlert(
    BuildContext context,
    List<Map<String, dynamic>> alerts,
  ) {
    final theme = Theme.of(context);
    return [
      Text(
        context.l10n.alerts,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      Column(
        children: alerts
            .map(
              (alert) => DashboardNotificationAlertCard(
                text: alert['text'] as String,
                icon: alert['icon'] as IconData,
                color: alert['color'] as Color,
                onTap: alert['onTap'] as VoidCallback?,
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 20),
    ];
  }
}
