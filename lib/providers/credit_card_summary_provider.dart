import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../data/enums/sync_status.dart';
import '../data/hive/models/credit_card_summary_model.dart';
import '../presentation/providers/sync_provider.dart';

final creditCardSummaryBoxProvider = Provider<Box<CreditCardSummaryModel>>((
  ref,
) {
  return Hive.box<CreditCardSummaryModel>('credit_card_summaries');
});

final creditCardSummariesProvider = StateNotifierProvider<
  CreditCardSummaryNotifier,
  List<CreditCardSummaryModel>
>((ref) {
  final box = ref.watch(creditCardSummaryBoxProvider);
  return CreditCardSummaryNotifier(box, ref);
});

class CreditCardSummaryNotifier
    extends StateNotifier<List<CreditCardSummaryModel>> {
  final Box<CreditCardSummaryModel> box;
  final Ref ref;

  CreditCardSummaryNotifier(this.box, this.ref) : super(box.values.toList());

  CreditCardSummaryModel? getSummaryByCardId(String cardId) {
    return box.values.where((summary) => summary.cardId == cardId).firstOrNull;
  }

  Future<void> _triggerSync() async {
    final syncService = ref.read(syncServiceProvider);
    if (await syncService.isOnline()) {
      ref.read(syncStatusProvider.notifier).state = SyncStatus.syncing;
      try {
        await syncService.syncData();
        ref.read(syncStatusProvider.notifier).state = SyncStatus.idle;
      } catch (e) {
        ref.read(syncStatusProvider.notifier).state = SyncStatus.error;
        rethrow;
      }
    }
  }

  Future<void> toggleLike(String cardId) async {
    final summary = getSummaryByCardId(cardId);
    if (summary == null) return;

    final now = DateTime.now().toUtc();
    if (summary.userLiked) {
      summary.userLiked = false;
      summary.feedbackAt = null;
    } else {
      summary.userLiked = true;
      summary.userDisliked = false;
      summary.feedbackAt = now;
    }
    summary.updatedAt = now;
    summary.syncPending = true;
    await summary.save();
    state = box.values.toList();
    await _triggerSync();
  }

  Future<void> toggleDislike(String cardId) async {
    final summary = getSummaryByCardId(cardId);
    if (summary == null) return;

    final now = DateTime.now().toUtc();
    if (summary.userDisliked) {
      summary.userDisliked = false;
      summary.feedbackAt = null;
    } else {
      summary.userDisliked = true;
      summary.userLiked = false;
      summary.feedbackAt = now;
    }
    summary.updatedAt = now;
    summary.syncPending = true;
    await summary.save();
    state = box.values.toList();
    await _triggerSync();
  }

  void reset() {
    box.clear();
    state = [];
  }
}
