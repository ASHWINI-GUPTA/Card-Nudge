import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/detected_message_model.dart';
import '../../services/navigation_service.dart';
import '../providers/bill_detection_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/format_provider.dart';
import '../widgets/bill_detection/bill_detection_ui.dart';
import '../widgets/bill_detection/bill_review_sheet.dart';
import '../widgets/bill_detection/paste_message_sheet.dart';
import 'skipped_messages_screen.dart';

/// Inbox of bills and payments found in bank messages, grouped by what the
/// user needs to do.
class DetectedBillsScreen extends ConsumerStatefulWidget {
  const DetectedBillsScreen({super.key});

  @override
  ConsumerState<DetectedBillsScreen> createState() =>
      _DetectedBillsScreenState();
}

class _DetectedBillsScreenState extends ConsumerState<DetectedBillsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from a system settings page.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final notifier = ref.read(billDetectionProvider.notifier);
    await notifier.checkPermissions();
    await notifier.syncNow();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = ref.watch(detectedMessagesProvider).valueOrNull ?? const [];
    final state = ref.watch(billDetectionProvider);
    final ready = all.where((m) => m.isReady).toList();
    final check = all.where((m) => m.needsReview && !m.isReady).toList();
    final done = all.where((m) => !m.needsReview && !m.isSkipped).toList();
    final skipped = all.where((m) => m.isSkipped).length;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Bill inbox'),
        actions: [
          TextButton(
            onPressed: () => PasteMessageSheet.show(context),
            child: const Text('Paste SMS'),
          ),
        ],
        bottom:
            state.syncing
                ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
                : null,
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 4, 2, 12),
              child: Text(
                ready.length + check.length == 0
                    ? 'No new bills'
                    : '${ready.length + check.length} bill${ready.length + check.length == 1 ? '' : 's'} found',
                style: theme.textTheme.headlineMedium,
              ),
            ),
            // Help is for an empty inbox; it must not bury waiting bills.
            _ListeningStatus(showHelp: ready.isEmpty && check.isEmpty),
            if (ready.isEmpty && check.isEmpty && done.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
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
              ),
            ..._section(theme, 'Ready to add · ${ready.length}', ready),
            ..._section(theme, 'Check these · ${check.length}', check),
            ..._section(theme, 'Done', done),
            if (skipped > 0)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text('Skipped messages ($skipped)'),
                trailing: const Icon(Icons.chevron_right),
                onTap:
                    () => NavigationService.navigateTo(
                      context,
                      const SkippedMessagesScreen(),
                    ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _section(
    ThemeData theme,
    String title,
    List<DetectedMessageModel> items,
  ) => [
    if (items.isNotEmpty) ...[
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      for (final m in items) _DetectedItemCard(key: ValueKey(m.id), message: m),
    ],
  ];
}

/// Says whether messages are being received, and how to fix it when not.
class _ListeningStatus extends ConsumerWidget {
  final bool showHelp;
  const _ListeningStatus({required this.showHelp});

  static String _ago(DateTime t) {
    final d = DateTime.now().toUtc().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return d.inDays == 1 ? '1 day ago' : '${d.inDays} days ago';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final state = ref.watch(billDetectionProvider);
    final last = ref.watch(lastBankMessageProvider);
    final notifier = ref.read(billDetectionProvider.notifier);
    final ok = state.permissionGranted;
    final foreground = ok ? cs.onSecondaryContainer : cs.onErrorContainer;

    return Column(
      children: [
        Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          color: ok ? cs.secondaryContainer : cs.errorContainer,
          child: ListTile(
            leading: Icon(
              ok ? Icons.sensors : Icons.warning_amber_rounded,
              color: foreground,
            ),
            title: Text(
              ok ? 'Listening' : 'Not receiving messages',
              style: theme.textTheme.titleSmall?.copyWith(color: foreground),
            ),
            subtitle: Text(
              !ok
                  ? 'Notification access is off'
                  : last == null
                  ? 'Waiting for the first bank message'
                  : 'Last bank message ${_ago(last)}',
              style: theme.textTheme.bodySmall?.copyWith(color: foreground),
            ),
            trailing:
                ok
                    ? null
                    : FilledButton(
                      onPressed: notifier.requestPermission,
                      child: const Text('Allow'),
                    ),
          ),
        ),
        if (!ok && showHelp)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            color: cs.surfaceContainer,
            child: Column(
              children: [
                const ListTile(title: Text("If bills still don't appear")),
                ListTile(
                  title: const Text('Battery: unrestricted'),
                  subtitle: const Text(
                    'Xiaomi, Oppo and Vivo stop background apps',
                  ),
                  trailing:
                      state.batteryUnrestricted
                          ? Icon(Icons.check_circle, color: cs.primary)
                          : TextButton(
                            onPressed: notifier.requestBatteryExemption,
                            child: const Text('Open'),
                          ),
                ),
                const ListTile(
                  title: Text('Keep SMS notifications on'),
                  subtitle: Text("Muted conversations can't be read"),
                ),
                ListTile(
                  title: const Text('Missed one?'),
                  subtitle: const Text('Paste its text instead'),
                  trailing: TextButton(
                    onPressed: () => PasteMessageSheet.show(context),
                    child: const Text('Paste'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DetectedItemCard extends ConsumerWidget {
  final DetectedMessageModel message;
  const _DetectedItemCard({super.key, required this.message});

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
    final unread = m.totalAmount == null && (m.isPayment || m.dueDate == null);

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      margin: const EdgeInsets.only(bottom: 10),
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
                  DetectionStatusChip(message: m),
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
              if (unread)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '“${m.body}”',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              else ...[
                Text(
                  m.totalAmount != null
                      ? fmt.formatCurrency(m.totalAmount!)
                      : '—',
                  style: theme.textTheme.titleLarge,
                ),
                Text(
                  [
                    card != null
                        ? BillDetectionUi.cardLabel(card)
                        : 'Which card?',
                    if (m.dueDate != null && !m.isPayment)
                      'due ${BillDetectionUi.dateFormat.format(m.dueDate!)}',
                  ].join(' · '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (m.note.isNotEmpty && !m.isReady) Text(m.note, style: muted),
              ],
              if (m.needsReview ||
                  m.canUndo ||
                  m.status == DetectionStatus.duplicate)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (m.status == DetectionStatus.duplicate)
                      TextButton(
                        onPressed: () => notifier.markNotDuplicate(m),
                        child: const Text('Not a duplicate'),
                      ),
                    if (m.isReady) ...[
                      TextButton(
                        onPressed: () => BillReviewSheet.show(context, m),
                        child: const Text('Edit'),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed:
                            () => BillReviewSheet.confirm(
                              ref,
                              ScaffoldMessenger.of(context),
                              m,
                            ),
                        child: Text(m.isPayment ? 'Record' : 'Add to dues'),
                      ),
                    ] else if (m.needsReview) ...[
                      TextButton(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await notifier.skip(m);
                          BillReviewSheet.showResult(
                            messenger,
                            'Moved to Skipped',
                            onUndo: () => notifier.restore(m),
                          );
                        },
                        child: const Text('Dismiss'),
                      ),
                      const SizedBox(width: 4),
                      FilledButton.tonal(
                        onPressed: () => BillReviewSheet.show(context, m),
                        child: Text(unread ? 'Fill in' : 'Complete'),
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
