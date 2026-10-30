import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../providers/format_provider.dart';

/// Interactive widget to drill down into a single card's 12-month spending pattern.
class SpendCardBreakdownWidget extends ConsumerStatefulWidget {
  final List<CreditCardModel> cards;
  final Map<String, List<double>> monthlyData; // cardId -> 12 values
  final Color Function(int index) getCardColor;
  final List<String> monthNames;

  const SpendCardBreakdownWidget({
    super.key,
    required this.cards,
    required this.monthlyData,
    required this.getCardColor,
    required this.monthNames,
  });

  @override
  ConsumerState<SpendCardBreakdownWidget> createState() =>
      _SpendCardBreakdownWidgetState();
}

class _SpendCardBreakdownWidgetState
    extends ConsumerState<SpendCardBreakdownWidget> {
  String? _selectedCardId;

  @override
  void initState() {
    super.initState();
    if (widget.cards.isNotEmpty) {
      _selectedCardId = widget.cards.first.id;
    }
  }

  @override
  void didUpdateWidget(covariant SpendCardBreakdownWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cards.isNotEmpty) {
      if (_selectedCardId == null ||
          !widget.cards.any((c) => c.id == _selectedCardId)) {
        _selectedCardId = widget.cards.first.id;
      }
    } else {
      _selectedCardId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final formatHelper = ref.watch(formatHelperProvider);

    if (widget.cards.isEmpty || _selectedCardId == null) {
      return const SizedBox.shrink();
    }

    final cardIndex =
        widget.cards.indexWhere((c) => c.id == _selectedCardId);
    final selectedCard =
        cardIndex >= 0 ? widget.cards[cardIndex] : widget.cards.first;
    final cardColor = widget.getCardColor(cardIndex >= 0 ? cardIndex : 0);
    final cardMonthly =
        widget.monthlyData[selectedCard.id] ?? List.filled(12, 0.0);

    final cardTotal = cardMonthly.fold<double>(0.0, (s, a) => s + a);
    final activeMonths = cardMonthly.where((a) => a > 0).length;
    final cardAvg = activeMonths > 0 ? cardTotal / activeMonths : 0.0;

    int peakMonthIndex = -1;
    double maxMonthSpend = 0.0;
    for (int i = 0; i < 12; i++) {
      if (cardMonthly[i] > maxMonthSpend) {
        maxMonthSpend = cardMonthly[i];
        peakMonthIndex = i;
      }
    }

    final chartMaxY = maxMonthSpend > 0 ? maxMonthSpend * 1.35 : 1000.0;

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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Card Drill-down',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  'Select a card to inspect',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Card selector chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: widget.cards.asMap().entries.map((entry) {
                  final i = entry.key;
                  final card = entry.value;
                  final isSelected = card.id == _selectedCardId;
                  final color = widget.getCardColor(i);

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: isSelected,
                      label: Text(card.name),
                      avatar: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      onSelected: (val) {
                        if (val) {
                          setState(() {
                            _selectedCardId = card.id;
                          });
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            // Summary row for selected card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardColor.withValues(alpha: isDark ? 0.12 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: cardColor.withValues(alpha: isDark ? 0.25 : 0.2),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildMiniStat(
                    context,
                    label: 'Card Total',
                    value: formatHelper.formatCurrency(cardTotal, decimalDigits: 0),
                    valueColor: cardColor,
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                  _buildMiniStat(
                    context,
                    label: 'Monthly Avg',
                    value: formatHelper.formatCurrency(cardAvg, decimalDigits: 0),
                  ),
                  Container(
                    width: 1,
                    height: 28,
                    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                  _buildMiniStat(
                    context,
                    label: 'Peak Month',
                    value: peakMonthIndex >= 0 &&
                            peakMonthIndex < widget.monthNames.length
                        ? widget.monthNames[peakMonthIndex]
                        : '—',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 12-month Bar Chart for this card
            SizedBox(
              height: 160,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: chartMaxY,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval:
                        (chartMaxY / 3).clamp(1.0, double.infinity),
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.3),
                      strokeWidth: 1,
                      dashArray: [4, 4],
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
                        final mName = group.x >= 0 &&
                                group.x < widget.monthNames.length
                            ? widget.monthNames[group.x]
                            : '';
                        return BarTooltipItem(
                          '$mName\n${formatHelper.formatCurrency(rod.toY)}',
                          TextStyle(
                            color: theme.colorScheme.onInverseSurface,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        );
                      },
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
                        getTitlesWidget: (val, _) => Text(
                          formatHelper.formatCurrencyCompact(val),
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
                        getTitlesWidget: (val, _) {
                          final idx = val.toInt();
                          if (idx >= 0 && idx < widget.monthNames.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                widget.monthNames[idx],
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
                  barGroups: List.generate(12, (m) {
                    final spend = cardMonthly[m];
                    final isPeak = m == peakMonthIndex && spend > 0;
                    return BarChartGroupData(
                      x: m,
                      barRods: [
                        BarChartRodData(
                          toY: spend,
                          gradient: LinearGradient(
                            colors: [
                              cardColor,
                              cardColor.withValues(alpha: isPeak ? 1.0 : 0.7),
                            ],
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                          ),
                          width: 14,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStat(
    BuildContext context, {
    required String label,
    required String value,
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: valueColor ?? theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
