import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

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

  CreditCardSummaryNotifier(this.box, this.ref) : super(box.values.toList()) {
    // Reflect summaries pulled by a background sync.
    _listenable.addListener(_onBoxChange);
  }

  late final ValueListenable<Box<CreditCardSummaryModel>> _listenable =
      box.listenable();

  void _onBoxChange() {
    if (mounted) state = box.values.toList();
  }

  @override
  void dispose() {
    _listenable.removeListener(_onBoxChange);
    super.dispose();
  }

  CreditCardSummaryModel? getSummaryByCardId(String cardId) {
    return box.values.where((summary) => summary.cardId == cardId).firstOrNull;
  }

  /// Pushes the local change. Never throws: if the sync fails the change
  /// stays saved locally (syncPending) and is retried on the next sync.
  Future<void> _triggerSync() async {
    await ref.read(syncControllerProvider).sync();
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
