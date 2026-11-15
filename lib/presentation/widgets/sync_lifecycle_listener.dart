import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/sync_provider.dart';

/// Runs a sync whenever the app comes back to the foreground or the device
/// reconnects to the network.
///
/// Without this, a sync only ran on a cold start or after a local edit, so
/// changes made on another device stayed invisible while this app was kept
/// alive in the background, and changes made offline stayed unpushed until
/// the next edit.
class SyncLifecycleListener extends ConsumerStatefulWidget {
  final Widget child;

  const SyncLifecycleListener({super.key, required this.child});

  @override
  ConsumerState<SyncLifecycleListener> createState() =>
      _SyncLifecycleListenerState();
}

class _SyncLifecycleListenerState extends ConsumerState<SyncLifecycleListener>
    with WidgetsBindingObserver {
  /// Avoids re-syncing on rapid pause/resume (permission dialogs, share
  /// sheets, notification shade).
  static const _minInterval = Duration(seconds: 20);

  DateTime? _lastTrigger;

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
    if (state == AppLifecycleState.resumed) {
      _sync();
    }
  }

  void _sync({bool force = false}) {
    final now = DateTime.now();
    if (!force &&
        _lastTrigger != null &&
        now.difference(_lastTrigger!) < _minInterval) {
      return;
    }
    _lastTrigger = now;
    ref.read(syncControllerProvider).sync();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<List<ConnectivityResult>>>(
      connectivityStatusProvider,
      (previous, next) {
        bool online(List<ConnectivityResult>? r) =>
            r != null && r.any((c) => c != ConnectivityResult.none);

        final wasOnline = online(previous?.valueOrNull);
        final isOnline = online(next.valueOrNull);

        // Only on an offline -> online transition, not the first event.
        if (previous?.hasValue == true && !wasOnline && isOnline) {
          _sync(force: true);
        }
      },
    );

    return widget.child;
  }
}
