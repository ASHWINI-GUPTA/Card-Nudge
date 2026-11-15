import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../providers/credit_card_provider.dart';
import '../providers/format_provider.dart';

class DashboardMonthWidget extends ConsumerWidget {
  final List<PaymentModel> data;
  const DashboardMonthWidget({super.key, this.data = const []});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final cards = ref.watch(creditCardProvider).valueOrNull ?? [];

    // Legend items
    final legendItems = [
      {
        'label': context.l10n.monthOnTime,
        'color': const Color(0xFF43A047), // Green 600
      },
      {
        'label': context.l10n.monthDelayed,
        'color': const Color(0xFFFFB300), // Amber 600
      },
      {
        'label': context.l10n.monthNotPaid,
        'color': const Color(0xFFE53935), // Red 600
      },
      {
        'label': context.l10n.monthNoData,
        'color': isDark ? const Color(0xFF455A64) : const Color(0xFFCFD8DC),
      },
    ];

    final months = [
      context.l10n.january,
      context.l10n.february,
      context.l10n.march,
      context.l10n.april,
      context.l10n.may,
      context.l10n.june,
      context.l10n.july,
      context.l10n.august,
      context.l10n.september,
      context.l10n.october,
      context.l10n.november,
      context.l10n.december,
    ];

    // Group payments by month for the current year
    final monthPayments = <int, List<PaymentModel>>{};
    for (var payment in data) {
      if (payment.dueDate.year == now.year) {
        final month = payment.dueDate.month;
        monthPayments.putIfAbsent(month, () => []).add(payment);
      }
    }

    // Determine status and colors for each month
    Color getMonthColor(int month) {
      if (month > now.month) {
        return legendItems[3]['color'] as Color; // Future
      }
      final payments = monthPayments[month] ?? [];
      if (payments.isEmpty) {
        return legendItems[3]['color'] as Color; // No data
      }
      final hasNotPaid = payments.any((p) => !p.isPaid);
      if (hasNotPaid) {
        return legendItems[2]['color'] as Color; // Not paid
      }
      final hasDelayed = payments.any((p) => p.isDelayed);
      if (hasDelayed) {
        return legendItems[1]['color'] as Color; // Delayed
      }
      return legendItems[0]['color'] as Color; // On time
    }

    String getMonthStatusLabel(int month) {
      if (month > now.month) {
        return context.l10n.monthFuture;
      }
      final payments = monthPayments[month] ?? [];
      if (payments.isEmpty) {
        return context.l10n.monthNoData;
      }
      final hasNotPaid = payments.any((p) => !p.isPaid);
      if (hasNotPaid) {
        return context.l10n.monthNotPaid;
      }
      final hasDelayed = payments.any((p) => p.isDelayed);
      if (hasDelayed) {
        return context.l10n.monthDelayed;
      }
      return context.l10n.monthOnTime;
    }

    void showMonthDetails(int monthIndex) {
      final monthNum = monthIndex + 1;
      final payments = monthPayments[monthNum] ?? [];
      final statusLabel = getMonthStatusLabel(monthNum);
      final statusColor = getMonthColor(monthNum);
      final monthName = months[monthIndex];
      final formatHelper = ref.read(formatHelperProvider);

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (bottomSheetContext) {
          final totalAmount = payments.fold<double>(
            0,
            (sum, p) => sum + (p.isPaid ? p.paidAmount : p.dueAmount),
          );

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$monthName ${now.year}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: statusColor, width: 1),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                if (payments.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${payments.length} payment${payments.length == 1 ? '' : 's'} • Total: ${formatHelper.formatCurrency(totalAmount)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (payments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.event_available_outlined,
                            size: 44,
                            color: theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            monthNum > now.month
                                ? 'Upcoming month — no dues yet'
                                : 'No payment records for this month',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: payments.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, idx) {
                        final payment = payments[idx];
                        final card = cards
                            .where((c) => c.id == payment.cardId)
                            .firstOrNull;
                        final cardName = card?.name ?? 'Credit Card';
                        final last4 =
                            card?.last4Digits.isNotEmpty == true
                                ? ' (•• ${card!.last4Digits})'
                                : '';

                        // Determine per-payment status, color, and icon
                        final bool isDelayed = payment.isDelayed;
                        final Color itemColor;
                        final IconData itemIcon;
                        final String itemStatusLabel;

                        if (!payment.isPaid) {
                          itemColor = const Color(0xFFE53935); // Red 600
                          itemIcon = Icons.pending_actions;
                          itemStatusLabel = context.l10n.monthNotPaid;
                        } else if (isDelayed) {
                          itemColor = const Color(0xFFFFB300); // Amber 600
                          itemIcon = Icons.schedule;
                          itemStatusLabel = context.l10n.monthDelayed;
                        } else {
                          itemColor = const Color(0xFF43A047); // Green 600
                          itemIcon = Icons.check_circle_outline;
                          itemStatusLabel = context.l10n.monthOnTime;
                        }

                        final Color itemTextColor =
                            (itemColor == const Color(0xFFFFB300) && !isDark)
                                ? const Color(0xFFB45309)
                                : itemColor;

                        final String subtitleText;
                        if (payment.isPaid && payment.paymentDate != null) {
                          subtitleText =
                              'Paid on ${DateFormat.MMMd().format(payment.paymentDate!.toLocal())} • Due ${DateFormat.MMMd().format(payment.dueDate.toLocal())}';
                        } else {
                          subtitleText =
                              'Due ${DateFormat.MMMd().format(payment.dueDate.toLocal())}';
                        }

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: itemColor.withValues(alpha: 0.15),
                            child: Icon(
                              itemIcon,
                              color: itemTextColor,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            '$cardName$last4',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(subtitleText),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                formatHelper.formatCurrency(
                                  payment.isPaid
                                      ? payment.paidAmount
                                      : payment.dueAmount,
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color:
                                      payment.isPaid
                                          ? theme.colorScheme.onSurface
                                          : const Color(0xFFE53935),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: itemColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: itemColor.withValues(alpha: 0.5),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  itemStatusLabel,
                                  style: TextStyle(
                                    color: itemTextColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.builder(
          shrinkWrap: true,
          itemCount: 12,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
          ),
          itemBuilder: (context, index) {
            final month = index + 1;
            final isCurrentMonth = month == now.month;
            final color = getMonthColor(month);

            return Material(
              color: color,
              borderRadius: BorderRadius.circular(12),
              elevation: isCurrentMonth ? 3 : 0,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => showMonthDetails(index),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border:
                        isCurrentMonth
                            ? Border.all(
                              color: Colors.white,
                              width: 2.2,
                            )
                            : null,
                  ),
                  child: Text(
                    months[index],
                    style: TextStyle(
                      color:
                          color == const Color(0xFFCFD8DC)
                              ? Colors.black87
                              : Colors.white,
                      fontWeight:
                          isCurrentMonth ? FontWeight.bold : FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        // Legend
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children:
            legendItems.map((item) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: item['color'] as Color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    item['label'] as String,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              );
            }).toList(),
        ),
      ],
    );
  }
}
