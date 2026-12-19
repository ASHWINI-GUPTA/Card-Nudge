import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/bill_detection_provider.dart';
import '../widgets/bill_detection/bill_detection_ui.dart';
import '../widgets/bill_detection/bill_review_sheet.dart';

/// Bank messages that were not offered as bills, so a wrong call can be
/// recovered.
class SkippedMessagesScreen extends ConsumerWidget {
  const SkippedMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final items =
        (ref.watch(detectedMessagesProvider).valueOrNull ?? const [])
            .where((m) => m.isSkipped)
            .toList();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Skipped')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text(
            'Messages are deleted after '
            '${BillDetectionNotifier.skippedRetention.inDays} days. '
            'OTP messages are never saved.',
            style: muted,
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text(
                'Nothing skipped.',
                textAlign: TextAlign.center,
                style: muted,
              ),
            ),
          for (final m in items)
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerLow,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        BillChip(
                          label: m.note.isEmpty ? 'Skipped' : m.note,
                          background: theme.colorScheme.surfaceContainerHighest,
                          foreground: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${BillDetectionUi.bankName(m)} · '
                            '${BillDetectionUi.shortDate.format(m.receivedAt.toLocal())}',
                            style: muted,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(m.body, maxLines: 3, overflow: TextOverflow.ellipsis),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () async {
                          final notifier = ref.read(
                            billDetectionProvider.notifier,
                          );
                          final messenger = ScaffoldMessenger.of(context);
                          await notifier.restore(m);
                          BillReviewSheet.showResult(
                            messenger,
                            'Moved to your inbox',
                            onUndo: () => notifier.skip(m),
                          );
                        },
                        child: const Text("It's a bill"),
                      ),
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
