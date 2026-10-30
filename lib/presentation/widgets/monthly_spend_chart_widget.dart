import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../helper/app_localizations_extension.dart';
import '../../services/navigation_service.dart';
import '../providers/format_provider.dart';
import '../screens/spend_analysis_screen.dart';

class MonthlySpendingChartWidget extends ConsumerWidget {
  final List<Map<String, dynamic>>
  data; // [{'month': 'Jan', 'amount': 5000}, ...]
  const MonthlySpendingChartWidget({super.key, this.data = const []});

  // Get the last 4 months as DateTime (1st of the month)
  List<DateTime> _getLastFourMonths(DateTime now) {
    final months = <DateTime>[];
    for (int i = 3; i >= 0; i--) {
      final monthDate = DateTime(now.year, now.month - i, 1);
      months.add(monthDate);
    }
    return months;
  }

  // Get spend amounts for the last 4 months, default to 0 if missing
  List<double> _getSpendValues(List<DateTime> months) {
    return months.map((month) {
      final entry = data.firstWhere(
        (d) {
          final entryDate = d['date'] as DateTime?;
          if (entryDate == null) return false;
          return entryDate.year == month.year && entryDate.month == month.month;
        },
        orElse: () => {'amount': 0.0},
      );
      return (entry['amount'] as num?)?.toDouble() ?? 0.0;
    }).toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formatHelper = ref.watch(formatHelperProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final monthsToShow = _getLastFourMonths(now);
    final spendValues = _getSpendValues(monthsToShow);

    final maxSpend = spendValues.fold<double>(0.0, (m, v) => v > m ? v : m);
    // Provide 35% headroom at the top so tooltips have plenty of space and never get cut off
    final chartMaxY = maxSpend > 0 ? maxSpend * 1.35 : 1000.0;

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
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: SizedBox(
              height: 180,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: chartMaxY,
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
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => theme.colorScheme.inverseSurface,
                      tooltipMargin: 6,
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final monthStr = DateFormat.MMMM().format(
                          monthsToShow[group.x],
                        );
                        return BarTooltipItem(
                          '$monthStr\n${formatHelper.formatCurrency(rod.toY)}',
                          TextStyle(
                            color: theme.colorScheme.onInverseSurface,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        );
                      },
                    ),
                  ),
                  barGroups: List.generate(monthsToShow.length, (i) {
                    final isCurrentMonth = i == monthsToShow.length - 1;
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: spendValues[i],
                          gradient: LinearGradient(
                            colors: [
                              theme.colorScheme.primary,
                              theme.colorScheme.primary.withValues(
                                alpha: isCurrentMonth ? 0.85 : 0.65,
                              ),
                            ],
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                          width: 22,
                        ),
                      ],
                    );
                  }),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        maxIncluded: false,
                        minIncluded: false,
                        reservedSize: 44,
                        getTitlesWidget:
                            (value, _) => Text(
                              formatHelper.formatCurrencyCompact(value),
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, _) {
                          final index = value.toInt();
                          if (index >= 0 && index < monthsToShow.length) {
                            final isCurrentMonth =
                                index == monthsToShow.length - 1;
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                DateFormat.MMM().format(monthsToShow[index]),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      isCurrentMonth
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                  color:
                                      isCurrentMonth
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          }
                          return const Text('');
                        },
                        interval: 1,
                      ),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
          InkWell(
            onTap:
                () => NavigationService.navigateTo(
                  context,
                  const SpendAnalysisScreen(),
                ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    context.l10n.spendAnalysisTitle,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
