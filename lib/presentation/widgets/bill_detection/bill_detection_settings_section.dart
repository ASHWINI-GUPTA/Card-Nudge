import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/navigation_service.dart';
import '../../providers/bill_detection_provider.dart';
import '../../providers/setting_provider.dart';
import '../../screens/detected_bills_screen.dart';
import '../../screens/learned_formats_screen.dart';
import 'bill_detection_setup_sheet.dart';

/// Tiles for the "Bill detection" group on the Settings screen.
class BillDetectionSettingsTiles extends ConsumerWidget {
  const BillDetectionSettingsTiles({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final st = ref.watch(billDetectionProvider);
    final reviewCount = ref.watch(billsToReviewCountProvider);
    final formats = ref.watch(learnedFormatsProvider).valueOrNull ?? const [];
    final notifier = ref.read(billDetectionProvider.notifier);

    Widget lead(IconData icon) => Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: theme.colorScheme.primary),
    );
    Widget divider() => Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
    );
    const bold = TextStyle(fontWeight: FontWeight.w600);

    if (!settings.notificationScanningEnabled) {
      return ListTile(
        leading: lead(Icons.mark_email_read_outlined),
        title: const Text('Auto-detect bills from SMS', style: bold),
        subtitle: const Text(
          'Reads bank messages on this phone and suggests dues. Works with no setup for most banks.',
        ),
        isThreeLine: true,
        trailing: FilledButton(
          onPressed: () => BillDetectionSetupSheet.show(context),
          child: const Text('Set up'),
        ),
      );
    }

    return Column(
      children: [
        SwitchListTile(
          secondary: lead(Icons.mark_email_read_outlined),
          title: const Text('Auto-detect bills', style: bold),
          subtitle: const Text('Reads SMS and bank apps on this phone'),
          value: true,
          onChanged: (v) => notifier.setEnabled(v),
        ),
        divider(),
        SwitchListTile(
          secondary: lead(Icons.done_all_rounded),
          title: const Text('Detect payments', style: bold),
          subtitle: const Text(
            'Suggest marking bills paid, fully or partly, from payment confirmations',
          ),
          value: settings.notificationAutoMarkPaid,
          onChanged: (v) => notifier.setDetectPayments(v),
        ),
        divider(),
        ListTile(
          leading: lead(Icons.inbox_outlined),
          title: const Text('Detected bills', style: bold),
          subtitle: Text(
            reviewCount > 0 ? '$reviewCount need a look' : 'Bills and payments found in your SMS',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (reviewCount > 0) Badge.count(count: reviewCount),
              const Icon(Icons.chevron_right),
            ],
          ),
          onTap: () => NavigationService.navigateTo(context, const DetectedBillsScreen()),
        ),
        divider(),
        ListTile(
          leading: lead(Icons.school_outlined),
          title: const Text('Learned formats', style: bold),
          subtitle: Text(
            formats.isEmpty ? 'None yet' : '${formats.length} bank${formats.length == 1 ? '' : 's'}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => NavigationService.navigateTo(context, const LearnedFormatsScreen()),
        ),
        if (!st.permissionGranted) ...[
          divider(),
          ListTile(
            leading: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
            title: const Text('Notification access is off', style: bold),
            subtitle: const Text('Card Nudge cannot see new bank messages until it is allowed.'),
            trailing: FilledButton.tonal(
              onPressed: notifier.requestPermission,
              child: const Text('Allow'),
            ),
          ),
        ],
      ],
    );
  }
}
