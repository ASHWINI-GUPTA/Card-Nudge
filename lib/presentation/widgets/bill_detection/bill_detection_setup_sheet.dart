import 'package:flutter/material.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/bill_detection_provider.dart';

/// Two-step setup: what it does → allow notification access.
class BillDetectionSetupSheet extends ConsumerStatefulWidget {
  const BillDetectionSetupSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const BillDetectionSetupSheet(),
  );

  @override
  ConsumerState<BillDetectionSetupSheet> createState() =>
      _BillDetectionSetupSheetState();
}

class _BillDetectionSetupSheetState
    extends ConsumerState<BillDetectionSetupSheet>
    with WidgetsBindingObserver {
  int _step = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user comes back from the system Notification access screen.
    if (state == AppLifecycleState.resumed) {
      ref.read(billDetectionProvider.notifier).checkPermissions();
    }
  }

  Future<void> _finish() async {
    await ref.read(billDetectionProvider.notifier).setEnabled(true);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      const AppSnackBar(
        content: Text(
          "Bill detection is on. You'll be asked before anything is added.",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final st = ref.watch(billDetectionProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(
              2,
              (i) => Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: i == 0 ? 6 : 0),
                  decoration: BoxDecoration(
                    color:
                        i <= _step
                            ? theme.colorScheme.primary
                            : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _hero(
            theme,
            _step == 0
                ? Icons.mark_email_read_outlined
                : Icons.notifications_active_outlined,
          ),
          const SizedBox(height: 16),
          if (_step == 0) ..._intro(theme) else ..._access(theme, st),
        ],
      ),
    );
  }

  Widget _hero(ThemeData theme, IconData icon) => Container(
    width: 64,
    height: 64,
    decoration: BoxDecoration(
      color: theme.colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Icon(icon, size: 32, color: theme.colorScheme.onPrimaryContainer),
  );

  List<Widget> _intro(ThemeData theme) => [
    Text(
      'Let your bank SMS fill in your dues',
      style: theme.textTheme.headlineSmall,
    ),
    const SizedBox(height: 12),
    _point(
      theme,
      Icons.bolt_outlined,
      'Works with no setup',
      'Statements, reminders and payment confirmations are picked up from bank messages.',
    ),
    _point(
      theme,
      Icons.lock_outline,
      'Stays on your phone',
      'Only card and bank messages are saved. Chats and OTPs never are. Skipped bank messages are deleted after 7 days.',
    ),
    _point(
      theme,
      Icons.task_alt_outlined,
      'You stay in control',
      'Nothing is added or marked paid until you confirm it.',
    ),
    _point(
      theme,
      Icons.touch_app_outlined,
      'Easy to correct',
      'If something is missing or wrong, tap another value, type it or pick a date.',
    ),
    const SizedBox(height: 16),
    SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: () => setState(() => _step = 1),
        child: const Text('Continue'),
      ),
    ),
  ];

  List<Widget> _access(ThemeData theme, BillDetectionState st) => [
    Text('Allow notification access', style: theme.textTheme.headlineSmall),
    const SizedBox(height: 8),
    Text(
      'Android will open a settings page. Find Card Nudge, turn it on, then come back.',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
    const SizedBox(height: 16),
    Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Notification access'),
            subtitle: Text(st.permissionGranted ? 'Allowed' : 'Required'),
            trailing:
                st.permissionGranted
                    ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                    : FilledButton.tonal(
                      onPressed:
                          () =>
                              ref
                                  .read(billDetectionProvider.notifier)
                                  .requestPermission(),
                      child: const Text('Open'),
                    ),
          ),
          ListTile(
            leading: const Icon(Icons.battery_charging_full_outlined),
            title: const Text('Battery: unrestricted'),
            subtitle: const Text('Optional. Helps on Xiaomi, Oppo and Vivo.'),
            trailing:
                st.batteryUnrestricted
                    ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                    : TextButton(
                      onPressed:
                          () =>
                              ref
                                  .read(billDetectionProvider.notifier)
                                  .requestBatteryExemption(),
                      child: const Text('Open'),
                    ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 16),
    SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: st.permissionGranted ? _finish : null,
        child: const Text('Done'),
      ),
    ),
  ];

  Widget _point(ThemeData theme, IconData icon, String title, String text) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: theme.colorScheme.secondaryContainer,
              child: Icon(
                icon,
                size: 20,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
