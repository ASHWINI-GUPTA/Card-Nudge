import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/hive/models/detected_message_model.dart';
import '../../../services/bill_detection/bill_reader.dart';
import '../../providers/bill_detection_provider.dart';
import '../../providers/format_provider.dart';
import 'bill_detection_ui.dart';
import 'bill_review_sheet.dart';

/// Add a bill from copied SMS or email text, for messages detection missed.
class PasteMessageSheet extends ConsumerStatefulWidget {
  const PasteMessageSheet({super.key});

  /// Shows the paste box, then the review sheet for the pasted message.
  static Future<void> show(BuildContext context) async {
    final msg = await showModalBottomSheet<DetectedMessageModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const PasteMessageSheet(),
    );
    if (msg == null || !context.mounted) return;
    if (msg.needsReview) {
      await BillReviewSheet.show(context, msg);
    } else {
      // Already tracked, applied or a duplicate: say so instead.
      BillReviewSheet.showResult(
        ScaffoldMessenger.of(context),
        '${BillDetectionUi.statusLabel(msg)}: ${msg.note}',
      );
    }
  }

  @override
  ConsumerState<PasteMessageSheet> createState() => _PasteMessageSheetState();
}

class _PasteMessageSheetState extends ConsumerState<PasteMessageSheet> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    setState(() => _busy = true);
    final msg = await ref
        .read(billDetectionProvider.notifier)
        .addPasted(_text.text);
    if (mounted) Navigator.pop(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = _text.text.trim();
    final otp = body.isNotEmpty && BillReader.isOtp(body);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add from a message', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Copy the SMS or email text and paste it here.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Your card statement…',
                border: OutlineInputBorder(),
              ),
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 12),
              _preview(theme, body, otp),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: body.isEmpty || otp || _busy ? null : _review,
                    child: const Text('Review bill'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview(ThemeData theme, String body, bool otp) {
    final fmt = ref.watch(formatHelperProvider);
    final r = BillReader.extract(
      sender: '',
      body: body,
      intent: BillIntent.reminder,
    );
    final found = [
      if (r.bankKey != null) BillReader.bankDisplayNames[r.bankKey]!,
      if (r.total != null) fmt.formatCurrency(r.total!.amount!),
      if (r.dueDate != null)
        'due ${BillDetectionUi.dateFormat.format(r.dueDate!.date!)}',
    ];
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color:
          otp
              ? theme.colorScheme.errorContainer
              : theme.colorScheme.primaryContainer,
      child: ListTile(
        title: Text(
          otp ? 'This looks like an OTP' : 'Found',
          style: theme.textTheme.titleSmall,
        ),
        subtitle: Text(
          otp
              ? 'OTP messages are never saved.'
              : found.isEmpty
              ? 'Nothing yet. You can fill it in on the next step.'
              : found.join(' · '),
        ),
      ),
    );
  }
}
