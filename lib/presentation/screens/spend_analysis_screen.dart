import 'dart:math';
import 'package:card_nudge/helper/calender_helper.dart';
import 'package:card_nudge/presentation/widgets/dashboard_compact_metric_tile.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../providers/spend_analysis_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/bank_provider.dart';
import '../providers/format_provider.dart';
import '../widgets/data_sync_progress_bar.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/spend_donut_chart_widget.dart';
import '../widgets/spend_card_breakdown_widget.dart';
import '../widgets/app_graphic_widget.dart';

enum SpendChartMode { bar, line }

class SpendAnalysisScreen extends ConsumerStatefulWidget {
  const SpendAnalysisScreen({super.key});

  @override
  ConsumerState<SpendAnalysisScreen> createState() =>
      _SpendAnalysisScreenState();
}

class _SpendAnalysisScreenState extends ConsumerState<SpendAnalysisScreen> {
  int? _selectedYear;
  SpendChartMode _chartMode = SpendChartMode.bar;
  final Set<String> _selectedCardIds = <String>{};

  static const List<Color> _cardColors = [
    Color(0xFF1976D2), // Blue
    Color(0xFF388E3C), // Green
    Color(0xFFE53935), // Red
    Color(0xFFF57C00), // Orange
    Color(0xFF7B1FA2), // Purple
    Color(0xFF00897B), // Teal
    Color(0xFFD81B60), // Pink
    Color(0xFF3949AB), // Indigo
    Color(0xFF00ACC1), // Cyan
    Color(0xFFFFB300), // Amber
  ];

  Color _getCardColor(int index) {
    return _cardColors[index % _cardColors.length];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    final spendService = ref.watch(spendAnalysisProvider);
    final formatHelper = ref.watch(formatHelperProvider);
    final cardsAsync = ref.watch(creditCardProvider);
    final years = spendService.availableYears();
    _selectedYear ??= years.isNotEmpty ? years.first : DateTime.now().year;

    final isFiltered = _selectedCardIds.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.l10n.spendAnalysisTitle,
          style: theme.textTheme.titleLarge?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: primary,
        leading: const BackButton(color: Colors.white),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: context.l10n.filterCardsLabel,
                icon: const Icon(Icons.filter_list_rounded),
                color: Colors.white,
                onPressed: () => _showFilterSheet(context),
              ),
              if (isFiltered)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.amberAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(2),
          child: DataSynchronizationProgressBar(),
        ),
      ),
      body: cardsAsync.when(
        data: (allCards) {
          final activeCards =
              allCards.where((c) => !c.isArchived).toList();

          if (years.isEmpty) {
            return AppGraphicPlaceholder(
              graphic: CardNudgeGraphicType.spendAnalytics,
              title: 'No Payment History Yet',
              subtitle:
                  'Log payments on your credit cards to see detailed annual spend insights, category rings, and monthly trend curves.',
            );
          }

          final filteredCards = _selectedCardIds.isEmpty
              ? activeCards
              : activeCards
                  .where((c) => _selectedCardIds.contains(c.id))
                  .toList();

          if (filteredCards.isEmpty) {
            return _buildEmptyState(
              context,
              icon: Icons.filter_alt_off_rounded,
              title: 'No Cards Selected',
              subtitle: 'Select at least one card to view spending analysis.',
              actionLabel: 'Reset Filter',
              onAction: () => setState(() => _selectedCardIds.clear()),
            );
          }

          final monthNames = CalenderHelper.getMonthNames(
            context.l10n,
            abbreviated: true,
          );

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(creditCardProvider);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Year Selector Chips
                  _buildYearChips(years),
                  const SizedBox(height: 14),

                  // 2. Hero Summary Card
                  _buildHeroSummaryCard(
                    context,
                    formatHelper,
                    spendService,
                    filteredCards,
                  ),
                  const SizedBox(height: 16),

                  // 3. 2x2 Insight Tiles
                  _buildInsightTiles(
                    context,
                    formatHelper,
                    spendService,
                    monthNames,
                  ),
                  const SizedBox(height: 24),

                  // 4. Monthly Spend Trend Chart with Toggle
                  _buildTrendChartSection(
                    context,
                    filteredCards,
                    spendService,
                    formatHelper,
                    monthNames,
                  ),
                  const SizedBox(height: 24),

                  // 5. Card Spend Breakdown (Donut Chart)
                  _buildDonutSection(
                    filteredCards,
                    spendService,
                  ),
                  const SizedBox(height: 24),

                  // 6. Per-Card Monthly Drill-down
                  SpendCardBreakdownWidget(
                    cards: filteredCards,
                    monthlyData: spendService.getMonthlySpend(_selectedYear!),
                    getCardColor: (i) => _getCardColor(i),
                    monthNames: monthNames,
                  ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CreditCardColorDotIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Text('Error loading spend analysis: $e'),
          ),
        ),
      ),
    );
  }

  /// 1. Modern Horizontal Year Selector Chips
  Widget _buildYearChips(List<int> years) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          Icon(
            Icons.calendar_today_rounded,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: years.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final year = years[index];
                final isSelected = year == _selectedYear;
                return ChoiceChip(
                  label: Text('$year'),
                  selected: isSelected,
                  onSelected: (val) {
                    if (val) {
                      setState(() => _selectedYear = year);
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 2. Hero Summary Card with YoY and Monthly Average
  Widget _buildHeroSummaryCard(
    BuildContext context,
    FormatHelper formatHelper,
    SpendAnalysisService service,
    List<CreditCardModel> filteredCards,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final totalSpend = service.getTotalSpend(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );
    final monthlyAvg = service.getMonthlyAverage(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );
    final activeMonths = service.getActiveMonthCount(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );
    final yoyChange = service.getYoYChangePercent(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );

    // YoY Badge text & colors
    final String yoyText;
    final Color yoyBg;
    final Color yoyFg;
    if (yoyChange == null) {
      yoyText = 'First Year';
      yoyBg = Colors.white.withValues(alpha: 0.2);
      yoyFg = Colors.white;
    } else if (yoyChange > 0) {
      yoyText = '▲ ${yoyChange.toStringAsFixed(1)}% vs ${_selectedYear! - 1}';
      yoyBg = const Color(0xFFFF5252).withValues(alpha: 0.25);
      yoyFg = const Color(0xFFFF8A80);
    } else if (yoyChange < 0) {
      yoyText = '▼ ${yoyChange.abs().toStringAsFixed(1)}% vs ${_selectedYear! - 1}';
      yoyBg = const Color(0xFF43A047).withValues(alpha: 0.25);
      yoyFg = const Color(0xFF81C784);
    } else {
      yoyText = '0% vs ${_selectedYear! - 1}';
      yoyBg = Colors.white.withValues(alpha: 0.2);
      yoyFg = Colors.white;
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  theme.colorScheme.primaryContainer.withValues(alpha: 0.8),
                  const Color(0xFF1E1E1E),
                ]
              : [
                  theme.colorScheme.primary,
                  theme.colorScheme.primary.withValues(alpha: 0.85),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.primary.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Header label + YoY Badge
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
                      Icons.insights_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'ANNUAL SPEND · $_selectedYear',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white70,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: yoyBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  yoyText,
                  style: TextStyle(
                    color: yoyFg,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Total Spend
          Text(
            formatHelper.formatCurrency(totalSpend),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 16),

          Divider(
            color: Colors.white.withValues(alpha: 0.2),
            height: 1,
          ),
          const SizedBox(height: 14),

          // Sub-metrics row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildHeroStat(
                label: 'MONTHLY AVG',
                value: formatHelper.formatCurrency(monthlyAvg, decimalDigits: 0),
              ),
              _buildHeroStat(
                label: 'ACTIVE MONTHS',
                value: '$activeMonths of 12',
              ),
              _buildHeroStat(
                label: 'CARDS TRACKED',
                value: '${filteredCards.length}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStat({required String label, required String value}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  /// 3. 2x2 Insight Tiles
  Widget _buildInsightTiles(
    BuildContext context,
    FormatHelper formatHelper,
    SpendAnalysisService service,
    List<String> monthNames,
  ) {
    final theme = Theme.of(context);
    final peak = service.getPeakMonth(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );
    final lowest = service.getLowestActiveMonth(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );
    final activeCount = service.getActiveMonthCount(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );
    final trend = service.getSpendTrend(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );

    // Peak Month data
    final peakTitle = 'Peak Month';
    final peakValue = peak != null && peak.monthIndex < monthNames.length
        ? monthNames[peak.monthIndex]
        : '—';
    final peakSubtitle = peak != null
        ? formatHelper.formatCurrency(peak.amount, decimalDigits: 0)
        : 'No spend';

    // Lowest Month data
    final lowestTitle = 'Lowest Month';
    final lowestValue = lowest != null && lowest.monthIndex < monthNames.length
        ? monthNames[lowest.monthIndex]
        : '—';
    final lowestSubtitle = lowest != null
        ? formatHelper.formatCurrency(lowest.amount, decimalDigits: 0)
        : 'No spend';

    // Active Months data
    final activeTitle = 'Active Months';
    final activeValue = '$activeCount Mos';
    final activeSubtitle = activeCount == 12
        ? 'Full year activity'
        : '$activeCount with spend';

    // Trend data
    final String trendTitle = 'Spend Trend';
    final String trendValue;
    final String trendSubtitle;
    final Color trendColor;
    final IconData trendIcon;
    switch (trend) {
      case 'rising':
        trendValue = 'Rising ▲';
        trendSubtitle = 'Recent spends higher';
        trendColor = theme.colorScheme.error;
        trendIcon = Icons.trending_up_rounded;
        break;
      case 'falling':
        trendValue = 'Cooling ▼';
        trendSubtitle = 'Recent spends lower';
        trendColor = const Color(0xFF43A047);
        trendIcon = Icons.trending_down_rounded;
        break;
      case 'steady':
      default:
        trendValue = 'Steady ━';
        trendSubtitle = 'Consistent pattern';
        trendColor = theme.colorScheme.primary;
        trendIcon = Icons.show_chart_rounded;
    }

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.30,
      children: [
        DashboardCompactMetricTile(
          title: peakTitle,
          value: peakValue,
          subtitle: peakSubtitle,
          icon: Icons.trending_up_rounded,
          color: const Color(0xFFE65100),
        ),
        DashboardCompactMetricTile(
          title: lowestTitle,
          value: lowestValue,
          subtitle: lowestSubtitle,
          icon: Icons.trending_down_rounded,
          color: const Color(0xFF00897B),
        ),
        DashboardCompactMetricTile(
          title: activeTitle,
          value: activeValue,
          subtitle: activeSubtitle,
          icon: Icons.calendar_month_rounded,
          color: const Color(0xFF7E57C2),
        ),
        DashboardCompactMetricTile(
          title: trendTitle,
          value: trendValue,
          subtitle: trendSubtitle,
          icon: trendIcon,
          color: trendColor,
        ),
      ],
    );
  }

  /// 4. Monthly Spend Trend Chart Section (Bar / Line Toggle)
  Widget _buildTrendChartSection(
    BuildContext context,
    List<CreditCardModel> filteredCards,
    SpendAnalysisService service,
    FormatHelper formatHelper,
    List<String> monthNames,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final monthlyData = service.getMonthlySpend(_selectedYear!);
    final dataByCard = {
      for (var c in filteredCards)
        c.id: monthlyData[c.id] ?? List.filled(12, 0.0),
    };

    double maxStack = 0;
    for (int m = 0; m < 12; m++) {
      maxStack = max(
        maxStack,
        filteredCards.fold(0.0, (sum, c) => sum + (dataByCard[c.id]![m])),
      );
    }
    final chartMaxY = maxStack > 0 ? maxStack * 1.35 : 1000.0;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.35 : 0.6,
          ),
          width: 1,
        ),
      ),
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with Segmented Button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Monthly Spend Trend',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                SegmentedButton<SpendChartMode>(
                  segments: const [
                    ButtonSegment(
                      value: SpendChartMode.bar,
                      icon: Icon(Icons.bar_chart_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: SpendChartMode.line,
                      icon: Icon(Icons.show_chart_rounded, size: 16),
                    ),
                  ],
                  selected: {_chartMode},
                  onSelectionChanged: (newSelection) {
                    setState(() => _chartMode = newSelection.first);
                  },
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Card color chips legend (compact)
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: filteredCards.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final card = filteredCards[index];
                  final color = _getCardColor(index);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: isDark ? 0.15 : 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: color.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          card.name,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // Chart area
            SizedBox(
              height: 220,
              child: _chartMode == SpendChartMode.bar
                  ? _buildStackedBarChart(
                      filteredCards,
                      dataByCard,
                      chartMaxY,
                      formatHelper,
                      monthNames,
                    )
                  : _buildMultiLineChart(
                      filteredCards,
                      dataByCard,
                      chartMaxY,
                      formatHelper,
                      monthNames,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Stacked Bar Chart with headroom and safe tooltips
  Widget _buildStackedBarChart(
    List<CreditCardModel> filteredCards,
    Map<String, List<double>> dataByCard,
    double chartMaxY,
    FormatHelper formatHelper,
    List<String> monthNames,
  ) {
    final theme = Theme.of(context);

    final barGroups = List.generate(12, (month) {
      double base = 0;
      final stacks = <BarChartRodStackItem>[];
      for (var entry in filteredCards.asMap().entries) {
        final color = _getCardColor(entry.key);
        final amount = dataByCard[entry.value.id]![month];
        stacks.add(BarChartRodStackItem(base, base + amount, color));
        base += amount;
      }
      return BarChartGroupData(
        x: month,
        barRods: [
          BarChartRodData(
            toY: base,
            rodStackItems: stacks,
            width: 15,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      );
    });

    return BarChart(
      BarChartData(
        minY: 0,
        maxY: chartMaxY,
        alignment: BarChartAlignment.spaceAround,
        groupsSpace: 8,
        barGroups: barGroups,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawHorizontalLine: true,
          drawVerticalLine: false,
          horizontalInterval: (chartMaxY / 3).clamp(1.0, double.infinity),
          getDrawingHorizontalLine: (value) => FlLine(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, _) {
                final idx = value.toInt();
                if (idx >= 0 && idx < monthNames.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      monthNames[idx],
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }
                return const Text('');
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              reservedSize: 42,
              showTitles: true,
              getTitlesWidget: (v, _) => Text(
                formatHelper.formatCurrencyCompact(v),
                style: TextStyle(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => theme.colorScheme.inverseSurface,
            tooltipMargin: 6,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItem: (group, _, rod, __) {
              final month = group.x;
              final mName = month >= 0 && month < monthNames.length
                  ? monthNames[month]
                  : '';
              final tooltip = StringBuffer('$mName\n');
              double total = 0.0;
              for (int i = rod.rodStackItems.length - 1; i >= 0; i--) {
                final card = filteredCards[i];
                final amount =
                    rod.rodStackItems[i].toY - rod.rodStackItems[i].fromY;
                if (amount > 0) {
                  total += amount;
                  tooltip.writeln(
                    '${card.name}: ${formatHelper.formatCurrency(amount, decimalDigits: 0)}',
                  );
                }
              }
              if (total > 0) {
                tooltip.write(
                  'Total: ${formatHelper.formatCurrency(total, decimalDigits: 0)}',
                );
              } else {
                tooltip.write('No spend');
              }
              return BarTooltipItem(
                tooltip.toString(),
                TextStyle(
                  color: theme.colorScheme.onInverseSurface,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Multi-line Chart comparing individual cards over 12 months
  Widget _buildMultiLineChart(
    List<CreditCardModel> filteredCards,
    Map<String, List<double>> dataByCard,
    double chartMaxY,
    FormatHelper formatHelper,
    List<String> monthNames,
  ) {
    final theme = Theme.of(context);

    final lineBarsData = <LineChartBarData>[];
    for (int i = 0; i < filteredCards.length; i++) {
      final card = filteredCards[i];
      final color = _getCardColor(i);
      final monthly = dataByCard[card.id] ?? List.filled(12, 0.0);

      final spots = List.generate(
        12,
        (m) => FlSpot(m.toDouble(), monthly[m]),
      );

      lineBarsData.add(
        LineChartBarData(
          spots: spots,
          isCurved: true,
          curveSmoothness: 0.25,
          color: color,
          barWidth: 2.5,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, percent, barData, index) {
              return FlDotCirclePainter(
                radius: 3,
                color: color,
                strokeWidth: 1.5,
                strokeColor: theme.colorScheme.surface,
              );
            },
          ),
          belowBarData: BarAreaData(
            show: true,
            color: color.withValues(alpha: 0.05),
          ),
        ),
      );
    }

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: chartMaxY,
        lineBarsData: lineBarsData,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (chartMaxY / 3).clamp(1.0, double.infinity),
          getDrawingHorizontalLine: (value) => FlLine(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              getTitlesWidget: (v, _) => Text(
                formatHelper.formatCurrencyCompact(v),
                style: TextStyle(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, _) {
                final idx = value.toInt();
                if (idx >= 0 && idx < monthNames.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      monthNames[idx],
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }
                return const Text('');
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => theme.colorScheme.inverseSurface,
            tooltipMargin: 6,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (touchedSpots) {
              if (touchedSpots.isEmpty) return [];
              final month = touchedSpots.first.x.toInt();
              final mName = month >= 0 && month < monthNames.length
                  ? monthNames[month]
                  : '';

              return touchedSpots.map((spot) {
                final card = filteredCards[spot.barIndex];
                final prefix = spot == touchedSpots.first ? '$mName\n' : '';
                return LineTooltipItem(
                  '$prefix${card.name}: ${formatHelper.formatCurrency(spot.y, decimalDigits: 0)}',
                  TextStyle(
                    color: theme.colorScheme.onInverseSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                );
              }).toList();
            },
          ),
        ),
      ),
    );
  }

  /// 5. Card Spend Breakdown Donut Section
  Widget _buildDonutSection(
    List<CreditCardModel> filteredCards,
    SpendAnalysisService service,
  ) {
    final totals = service.getSpendByYear(_selectedYear!);
    final totalSpend = service.getTotalSpend(
      _selectedYear!,
      selectedCardIds: _selectedCardIds,
    );

    return SpendDonutChartWidget(
      cards: filteredCards,
      cardSpends: totals,
      totalSpend: totalSpend,
      getCardColor: (i) => _getCardColor(i),
    );
  }

  /// Empty state builder with optional action
  Widget _buildEmptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Card Filter Bottom Sheet with clear/apply controls
  void _showFilterSheet(BuildContext context) {
    final l10n = context.l10n;
    final tempCardIds = Set<String>.from(_selectedCardIds);
    final cards = ref.read(creditCardProvider).valueOrNull ?? [];
    final activeCards = cards.where((c) => !c.isArchived).toList();
    final primary = Theme.of(context).colorScheme.primary;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.filterCardsLabel,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: activeCards.length,
                  itemBuilder: (context, index) {
                    final card = activeCards[index];
                    final isSelected = tempCardIds.isEmpty ||
                        tempCardIds.contains(card.id);
                    final color = _getCardColor(index);
                    return CheckboxListTile(
                      secondary: CircleAvatar(
                        backgroundColor: color,
                        radius: 14,
                      ),
                      title: Text(card.name),
                      subtitle: Text(
                        ref.read(bankProvider.notifier).get(card.bankId ?? '').name,
                      ),
                      value: isSelected,
                      onChanged: (value) => setSheetState(() {
                        if (value == true) {
                          tempCardIds.add(card.id);
                        } else {
                          // If tempCardIds was empty (meaning all selected), initialize with all minus this one
                          if (tempCardIds.isEmpty) {
                            tempCardIds.addAll(
                              activeCards.map((c) => c.id),
                            );
                          }
                          tempCardIds.remove(card.id);
                        }
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                      ),
                      onPressed: () => setSheetState(() => tempCardIds.clear()),
                      child: Text(l10n.clearButton),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        setState(() {
                          _selectedCardIds
                            ..clear()
                            ..addAll(tempCardIds);
                        });
                        Navigator.pop(modalContext);
                      },
                      child: Text(l10n.applyButton),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
