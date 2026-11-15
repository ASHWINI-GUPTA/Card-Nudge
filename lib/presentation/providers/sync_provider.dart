// providers.dart
import 'package:card_nudge/data/enums/sync_status.dart';
import 'package:card_nudge/data/hive/storage/payment_storage.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/hive/storage/bank_storage.dart';
import '../../data/hive/storage/credit_card_storage.dart';
import '../../data/hive/storage/credit_card_summary_storage.dart';
import '../../data/hive/storage/delete_queue_entry_storage.dart';
import '../../data/hive/storage/setting_storage.dart';
import '../../services/sync_service.dart';

final syncStatusProvider = StateProvider<SyncStatus>((ref) => SyncStatus.idle);

final syncServiceProvider = Provider<SyncService>((ref) {
  final supabase = Supabase.instance.client;
  final bankBox = BankStorage.getBox();
  final cardBox = CreditCardStorage.getBox();
  final cardSummaryBox = CreditCardSummaryStorage.getBox();
  final paymentBox = PaymentStorage.getBox();
  final settingsBox = SettingStorage.getBox();
  final deleteQueueBox = DeleteQueueEntryStorage.getBox();
  final connectivity = Connectivity();
  return SyncService(
    supabase: supabase,
    bankBox: bankBox,
    cardBox: cardBox,
    cardSummaryBox: cardSummaryBox,
    paymentBox: paymentBox,
    settingsBox: settingsBox,
    deleteQueueBox: deleteQueueBox,
    connectivity: connectivity,
  );
});

final connectivityStatusProvider = StreamProvider<List<ConnectivityResult>>((
  ref,
) {
  final connectivity = Connectivity();
  return connectivity.onConnectivityChanged;
});

enum SyncOutcome { synced, skipped, failed }

final syncControllerProvider = Provider<SyncController>((ref) {
  return SyncController(ref);
});

/// Single entry point for every sync trigger in the app (data edits, app
/// start, app resume, reconnect, the manual "Sync Data" button).
///
/// Keeps [syncStatusProvider] accurate and never throws: a failed sync leaves
/// the local change saved and `syncPending`, so it is retried on the next
/// trigger instead of surfacing as an error on an edit that did succeed.
class SyncController {
  final Ref _ref;

  SyncController(this._ref);

  bool get canSync => _ref.read(syncServiceProvider).canSync;

  Future<SyncOutcome> sync() async {
    final service = _ref.read(syncServiceProvider);

    if (!service.canSync) {
      return SyncOutcome.skipped;
    }

    if (!await service.isOnline()) {
      return SyncOutcome.skipped;
    }

    _setStatus(SyncStatus.syncing);
    try {
      await service.syncData();
      _setStatus(SyncStatus.idle);
      return SyncOutcome.synced;
    } catch (e) {
      debugPrint('SyncController: sync failed: $e');
      _setStatus(SyncStatus.error);
      return SyncOutcome.failed;
    }
  }

  void _setStatus(SyncStatus status) {
    try {
      _ref.read(syncStatusProvider.notifier).state = status;
    } catch (e) {
      debugPrint('SyncController: could not update status: $e');
    }
  }
}
