import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/detected_message_model.dart';
import '../providers/bill_detection_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/format_provider.dart';
import '../widgets/bill_detection/bill_detection_ui.dart';
import '../widgets/bill_detection/bill_review_sheet.dart';

enum _Filter { all, review, done, reminders }

/// Inbox of bills and payments found in bank messages.
class DetectedBillsScreen extends ConsumerStatefulWidget {
  const DetectedBillsScreen({super.key});

  @override
  ConsumerState<DetectedBillsScreen> createState() =>
      _DetectedBillsScreenState();
}

class _DetectedBillsScreenState extends ConsumerState<DetectedBillsScreen> {
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(billDetectionProvider.notifier).syncNow();
    });
  }

  bool _matches(DetectedMessageModel m) {
    if (m.status == DetectionStatus.dismissed) return false;
    return switch (_filter) {
      _Filter.all => true,
      _Filter.review => m.needsReview,
      _Filter.done =>
        m.status == DetectionStatus.added ||
            m.status == DetectionStatus.paid ||
            m.status == DetectionStatus.partial,
      _Filter.reminders =>
        m.status == DetectionStatus.reminder || m.status == DetectionStatus.info,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = ref.watch(detectedMessagesProvider).valueOrNull ?? const [];
    final reviewCount = all.where((m) => m.needsReview).length;
    final items = all.where(_matches).toList();
    final syncing = ref.watch(billDetectionProvider).syncing;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detected bills'),
        bottom:
            syncing
                ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
                : null,
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(billDetectionProvider.notifier).syncNow(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  for (final f in _Filter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: _filter == f,
                        showCheckmark: false,
                        label: Text(switch (f) {
                          _Filter.all => 'All',
                          _Filter.review =>
                            reviewCount > 0
                                ? 'Needs a look · $reviewCount'
                                : 'Needs a look',
                          _Filter.done => 'Added & paid',
                          _Filter.reminders => 'Reminders',
                        }),
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
                ],
              ),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 48,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Nothing here yet.\nBills from your bank SMS will appear here.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final m in items) _DetectedItemCard(message: m),
          ],
        ),
      ),
    );
  }
}

class _DetectedItemCard extends ConsumerWidget {
  final DetectedMessageModel message;
  const _DetectedItemCard({required this.message});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = message;
    final theme = Theme.of(context);
    final fmt = ref.watch(formatHelperProvider);
    final cards =
        ref.watch(creditCardProvider).valueOrNull ?? const <CreditCardModel>[];
    final card = BillDetectionUi.card(cards, m.cardId);
    final notifier = ref.read(billDetectionProvider.notifier);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: m.needsReview ? () => BillReviewSheet.show(context, m) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DetectionStatusChip(status: m.status),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${BillDetectionUi.bankName(m)} · ${BillDetectionUi.kindLabel(m)}',
                      style: muted,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                m.totalAmount != null ? fmt.formatCurrency(m.totalAmount!) : '—',
                style: theme.textTheme.titleLarge,
              ),
              Text.rich(
                TextSpan(
                  children: [
                    card != null
                        ? TextSpan(text: BillDetectionUi.cardLabel(card))
                        : TextSpan(
                          text: 'Which card?',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                    if (m.dueDate != null && !m.isPayment)
                      TextSpan(
                        text: ' · due ${BillDetectionUi.dateFormat.format(m.dueDate!)}',
                      ),
                  ],
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (m.note.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(m.note, style: muted),
              ],
              if (m.needsReview || m.canUndo)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (m.needsReview) ...[
                      TextButton(
                        onPressed: () => notifier.dismiss(m),
                        child: const Text('Dismiss'),
                      ),
                      const SizedBox(width: 4),
                      FilledButton.tonal(
                        onPressed: () => BillReviewSheet.show(context, m),
                        child: const Text('Review'),
                      ),
                    ],
                    if (m.canUndo)
                      TextButton(
                        onPressed: () => notifier.undo(m),
                        child: const Text('Undo'),
                      ),
                  ],
                )
              else
                const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}
