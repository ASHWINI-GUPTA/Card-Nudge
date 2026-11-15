import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/bill_detection/bill_reader.dart';
import '../providers/bill_detection_provider.dart';
import '../widgets/bill_detection/bill_detection_ui.dart';

/// Bank formats learned from the user's corrections in the review sheet.
class LearnedFormatsScreen extends ConsumerWidget {
  const LearnedFormatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final formats = ref.watch(learnedFormatsProvider).valueOrNull ?? const [];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Learned formats')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'The built-in reader handles common formats from most Indian banks. '
                'When you fix a message and choose "Remember", Card Nudge learns that '
                "bank's format and lists it here.",
                style: muted,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (formats.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text(
                'No learned formats yet.',
                textAlign: TextAlign.center,
                style: muted,
              ),
            ),
          for (final f in formats)
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerLow,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(
                  BillReader.bankDisplayNames[f.bankKey] ?? f.bankKey,
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(
                  [
                    if (f.totalAnchor != null) 'Total due after "${f.totalAnchor}"',
                    if (f.minAnchor != null) 'Min due after "${f.minAnchor}"',
                    if (f.dateAnchor != null) 'Due date after "${f.dateAnchor}"',
                    'Learned ${BillDetectionUi.dateFormat.format(f.learnedAt.toLocal())} · used ${f.hitCount}×',
                  ].join('\n'),
                ),
                isThreeLine: true,
                trailing: TextButton(
                  onPressed: () => ref
                      .read(billDetectionProvider.notifier)
                      .forgetFormat(f.bankKey),
                  child: const Text('Forget'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
