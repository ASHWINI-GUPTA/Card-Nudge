import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/hive/models/payment_model.dart';
import 'payment_provider.dart';

/// Provides utility methods to compute spend totals grouped by year and card.
final spendAnalysisProvider = Provider<SpendAnalysisService>((ref) {
  return SpendAnalysisService(ref);
});

class SpendAnalysisService {
  final Ref ref;
  SpendAnalysisService(this.ref);

  /// Returns a map of cardId -> total spent in the given [year].
  /// Spent is computed as the sum of `paidAmount` for payments whose
  /// paymentDate falls in the given year. If paymentDate is null but
  /// payment is marked paid, it uses UTC now year as a fallback.
  Map<String, double> getSpendByYear(int year) {
    final payments = ref.read(paymentProvider).valueOrNull ?? [];
    final Map<String, double> totals = {};

    for (final PaymentModel p in payments) {
      if (!p.isPaid) {
        continue; // only consider paid amounts for historical spend
      }

      final date = p.paymentDate ?? DateTime.now().toUtc();
      if (date.year != year) continue;

      totals[p.cardId] = (totals[p.cardId] ?? 0) + (p.paidAmount);
    }

    return totals;
  }

  /// Returns a map of cardId -> list of 12 monthly spends (index 0=Jan ... 11=Dec)
  /// for the given [year]. Monthly spend is the sum of `paidAmount` for payments
  /// whose paymentDate month falls in that month of the year.
  /// If paymentDate is null but payment is marked paid and year matches, it uses
  /// UTC now month as a fallback.
  Map<String, List<double>> getMonthlySpend(int year) {
    final payments = ref.read(paymentProvider).valueOrNull ?? [];
    final Map<String, List<double>> monthly = {};

    for (final PaymentModel p in payments) {
      if (!p.isPaid) continue;

      final date = p.paymentDate ?? DateTime.now().toUtc();
      if (date.year != year) continue;

      final cardId = p.cardId;
      monthly[cardId] ??= List.filled(12, 0.0);
      final monthIndex = date.month - 1;
      monthly[cardId]![monthIndex] += p.paidAmount;
    }

    return monthly;
  }

  /// Returns the list of years present in payments (paid payments) for quick selection.
  List<int> availableYears() {
    final payments = ref.read(paymentProvider).valueOrNull ?? [];
    final years = <int>{};
    for (final p in payments) {
      if (!p.isPaid) continue;
      final date = p.paymentDate ?? DateTime.now().toUtc();
      years.add(date.year);
    }
    final list = years.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  /// Calculates total spend in [year] across [selectedCardIds] (or all cards if null/empty).
  double getTotalSpend(int year, {Set<String>? selectedCardIds}) {
    final totals = getSpendByYear(year);
    double sum = 0.0;
    for (final entry in totals.entries) {
      if (selectedCardIds == null ||
          selectedCardIds.isEmpty ||
          selectedCardIds.contains(entry.key)) {
        sum += entry.value;
      }
    }
    return sum;
  }

  /// Returns aggregated 12-month totals across [selectedCardIds] (or all cards if null/empty).
  List<double> getAggregatedMonthlySpend(int year, {Set<String>? selectedCardIds}) {
    final monthlyData = getMonthlySpend(year);
    final aggregated = List.filled(12, 0.0);
    for (final entry in monthlyData.entries) {
      if (selectedCardIds == null ||
          selectedCardIds.isEmpty ||
          selectedCardIds.contains(entry.key)) {
        for (int m = 0; m < 12; m++) {
          aggregated[m] += entry.value[m];
        }
      }
    }
    return aggregated;
  }

  /// Calculates monthly average spend in [year] over active months.
  /// If no months have spend, returns 0.0.
  double getMonthlyAverage(int year, {Set<String>? selectedCardIds}) {
    final activeMonths = getActiveMonthCount(year, selectedCardIds: selectedCardIds);
    if (activeMonths == 0) return 0.0;
    final total = getTotalSpend(year, selectedCardIds: selectedCardIds);
    return total / activeMonths;
  }

  /// Calculates Year-over-Year percentage change compared to [year] - 1.
  /// Returns null if previous year has no recorded payments.
  double? getYoYChangePercent(int year, {Set<String>? selectedCardIds}) {
    final years = availableYears();
    final prevYear = year - 1;
    if (!years.contains(prevYear)) return null;

    final prevTotal = getTotalSpend(prevYear, selectedCardIds: selectedCardIds);
    final currentTotal = getTotalSpend(year, selectedCardIds: selectedCardIds);

    if (prevTotal <= 0) {
      return currentTotal > 0 ? 100.0 : 0.0;
    }
    return ((currentTotal - prevTotal) / prevTotal) * 100;
  }

  /// Returns the month (0-11) with the highest spend, or null if all months are 0.
  ({int monthIndex, double amount})? getPeakMonth(
    int year, {
    Set<String>? selectedCardIds,
  }) {
    final monthly = getAggregatedMonthlySpend(year, selectedCardIds: selectedCardIds);
    int peakIndex = -1;
    double maxAmount = 0.0;
    for (int i = 0; i < 12; i++) {
      if (monthly[i] > maxAmount) {
        maxAmount = monthly[i];
        peakIndex = i;
      }
    }
    if (peakIndex == -1 || maxAmount <= 0) return null;
    return (monthIndex: peakIndex, amount: maxAmount);
  }

  /// Returns the month (0-11) with the lowest non-zero spend, or null if all months are 0.
  ({int monthIndex, double amount})? getLowestActiveMonth(
    int year, {
    Set<String>? selectedCardIds,
  }) {
    final monthly = getAggregatedMonthlySpend(year, selectedCardIds: selectedCardIds);
    int lowestIndex = -1;
    double minAmount = double.infinity;
    for (int i = 0; i < 12; i++) {
      if (monthly[i] > 0 && monthly[i] < minAmount) {
        minAmount = monthly[i];
        lowestIndex = i;
      }
    }
    if (lowestIndex == -1 || minAmount == double.infinity) return null;
    return (monthIndex: lowestIndex, amount: minAmount);
  }

  /// Returns count of months in [year] with spend > 0.
  int getActiveMonthCount(int year, {Set<String>? selectedCardIds}) {
    final monthly = getAggregatedMonthlySpend(year, selectedCardIds: selectedCardIds);
    return monthly.where((amount) => amount > 0).length;
  }

  /// Returns spending trajectory: 'rising', 'falling', or 'steady'.
  String getSpendTrend(int year, {Set<String>? selectedCardIds}) {
    final monthly = getAggregatedMonthlySpend(year, selectedCardIds: selectedCardIds);
    final activeIndices = <int>[];
    for (int i = 0; i < 12; i++) {
      if (monthly[i] > 0) activeIndices.add(i);
    }
    if (activeIndices.length < 2) return 'steady';

    // Compare recent active month(s) with prior active month(s)
    final mid = activeIndices.length ~/ 2;
    final firstHalf = activeIndices.sublist(0, mid);
    final secondHalf = activeIndices.sublist(mid);

    final firstAvg =
        firstHalf.fold<double>(0.0, (s, i) => s + monthly[i]) / firstHalf.length;
    final secondAvg =
        secondHalf.fold<double>(0.0, (s, i) => s + monthly[i]) / secondHalf.length;

    if (firstAvg <= 0) return secondAvg > 0 ? 'rising' : 'steady';

    final diffRatio = (secondAvg - firstAvg) / firstAvg;
    if (diffRatio > 0.08) return 'rising';
    if (diffRatio < -0.08) return 'falling';
    return 'steady';
  }

  /// Returns map of cardId -> percentage (0.0 to 100.0) of total spend.
  Map<String, double> getCardSharePercent(int year, {Set<String>? selectedCardIds}) {
    final totals = getSpendByYear(year);
    final filtered = <String, double>{};
    double totalSum = 0.0;

    for (final entry in totals.entries) {
      if (selectedCardIds == null ||
          selectedCardIds.isEmpty ||
          selectedCardIds.contains(entry.key)) {
        filtered[entry.key] = entry.value;
        totalSum += entry.value;
      }
    }

    if (totalSum <= 0) return {};

    final shares = <String, double>{};
    for (final entry in filtered.entries) {
      shares[entry.key] = (entry.value / totalSum) * 100;
    }
    return shares;
  }

  /// Returns 12-month spend array for a specific card.
  List<double> getSingleCardMonthlySpend(String cardId, int year) {
    final monthlyData = getMonthlySpend(year);
    return monthlyData[cardId] ?? List.filled(12, 0.0);
  }
}
