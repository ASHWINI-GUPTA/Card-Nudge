import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/hive/models/bank_model.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/detected_message_model.dart';
import '../../data/hive/models/learned_format_model.dart';
import '../../data/hive/models/payment_model.dart';
import '../../data/hive/storage/bank_storage.dart';
import '../../data/hive/storage/bill_detection_storage.dart';
import '../../data/hive/storage/credit_card_storage.dart';
import '../../data/hive/storage/payment_storage.dart';
import '../../services/bill_detection/bill_matcher.dart';
import '../../services/bill_detection/bill_reader.dart';
import '../../services/notification_listener_channel.dart';
import 'credit_card_provider.dart';
import 'payment_provider.dart';
import 'setting_provider.dart';

// ------------------------------------------------------------------ Lists

final detectedMessagesProvider = StreamProvider<List<DetectedMessageModel>>((
  ref,
) async* {
  final box = BillDetectionStorage.messages;
  List<DetectedMessageModel> sorted() =>
      box.values.toList()..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
  yield sorted();
  await for (final _ in box.watch()) {
    yield sorted();
  }
});

final learnedFormatsProvider = StreamProvider<List<LearnedFormatModel>>((
  ref,
) async* {
  final box = BillDetectionStorage.formats;
  yield box.values.toList();
  await for (final _ in box.watch()) {
    yield box.values.toList();
  }
});

/// Number of detected bills waiting for the user (0 when the feature is off).
final billsToReviewCountProvider = Provider<int>((ref) {
  final enabled = ref.watch(
    settingsProvider.select((s) => s.notificationScanningEnabled),
  );
  if (!enabled) return 0;
  final list = ref.watch(detectedMessagesProvider).valueOrNull ?? const [];
  return list.where((m) => m.needsReview).length;
});

// ------------------------------------------------------------------ State

class BillDetectionState {
  final bool permissionGranted;
  final bool batteryUnrestricted;
  final bool syncing;

  const BillDetectionState({
    this.permissionGranted = false,
    this.batteryUnrestricted = false,
    this.syncing = false,
  });

  BillDetectionState copyWith({
    bool? permissionGranted,
    bool? batteryUnrestricted,
    bool? syncing,
  }) => BillDetectionState(
    permissionGranted: permissionGranted ?? this.permissionGranted,
    batteryUnrestricted: batteryUnrestricted ?? this.batteryUnrestricted,
    syncing: syncing ?? this.syncing,
  );
}

final billDetectionProvider =
    StateNotifierProvider<BillDetectionNotifier, BillDetectionState>(
      (ref) => BillDetectionNotifier(ref),
    );

/// Fields the user fixed in the review sheet, keyed by `total`, `min`,
/// `date`, `card`, each holding the learned anchor words.
typedef TaughtAnchors = Map<String, String>;

class BillDetectionNotifier extends StateNotifier<BillDetectionState> {
  final Ref _ref;

  BillDetectionNotifier(this._ref) : super(const BillDetectionState()) {
    checkPermissions();
  }

  bool get _enabled => _ref.read(settingsProvider).notificationScanningEnabled;

  // ---------------------------------------------------------------- Setup

  Future<void> checkPermissions() async {
    final granted = await NotificationListenerChannel.isPermissionGranted();
    final battery =
        await NotificationListenerChannel.isBatteryOptimizationIgnored();
    if (!mounted) return;
    state = state.copyWith(
      permissionGranted: granted,
      batteryUnrestricted: battery,
    );
  }

  Future<void> requestPermission() =>
      NotificationListenerChannel.requestPermission();

  Future<void> requestBatteryExemption() =>
      NotificationListenerChannel.requestIgnoreBatteryOptimization();

  Future<void> setEnabled(bool enabled) async {
    await _ref
        .read(settingsProvider.notifier)
        .updateNotificationScanning(enabled);
    if (enabled) {
      await syncNow();
    } else {
      await NotificationListenerChannel.cancelBillNotification();
    }
  }

  Future<void> setDetectPayments(bool value) => _ref
      .read(settingsProvider.notifier)
      .updateNotificationAutoMarkPaid(value);

  /// True once if the app was opened from the native "Bill found" notification.
  Future<bool> consumeOpenInboxAction() async {
    final action = await NotificationListenerChannel.consumeLaunchAction();
    return action == NotificationListenerChannel.openDetectedBills;
  }

  // ---------------------------------------------------------------- Sync

  List<CreditCardModel> get _cards => CreditCardStorage.getBox().values.toList();
  List<BankModel> get _banks => BankStorage.getBox().values.toList();
  List<PaymentModel> get _payments => PaymentStorage.getBox().values.toList();

  /// Reads newly captured messages, stores the ones that look like bills or
  /// payments, and acknowledges them to the native buffer.
  Future<void> syncNow() async {
    if (!_enabled || state.syncing) return;
    state = state.copyWith(syncing: true);
    try {
      final captured = await NotificationListenerChannel.peekMessages();
      final box = BillDetectionStorage.messages;
      final settings = _ref.read(settingsProvider);
      final handled = <String>[];

      for (final m in captured) {
        handled.add(m.id);
        if (m.id.isEmpty || box.containsKey(m.id)) continue;
        final detected = _evaluate(
          m,
          detectPayments: settings.notificationAutoMarkPaid,
        );
        if (detected != null) await box.put(detected.id, detected);
      }
      await NotificationListenerChannel.ackMessages(handled);

      // Re-check items still waiting: a bill added manually since may have
      // turned a statement into an already-tracked reminder.
      for (final msg in box.values.where((m) => m.needsReview).toList()) {
        _assess(msg);
        await msg.save();
      }
      await _prune();
      await _updateNativeNotification();
    } catch (e, st) {
      debugPrint('Bill detection sync failed: $e\n$st');
    } finally {
      if (mounted) state = state.copyWith(syncing: false);
    }
  }

  DetectedMessageModel? _evaluate(
    CapturedMessage m, {
    required bool detectPayments,
  }) {
    final formats = BillDetectionStorage.formats;
    final reading = BillReader.read(
      sender: m.sender,
      body: m.body,
      learnedFor: (key) => formats.get(key)?.anchors,
    );
    if (reading.intent == BillIntent.ignore) return null; // never stored
    if (reading.intent == BillIntent.payment && !detectPayments) return null;

    if (reading.usedLearnedFormat && reading.bankKey != null) {
      final f = formats.get(reading.bankKey);
      if (f != null) {
        f.hitCount++;
        f.save();
      }
    }

    final match = BillMatcher.matchCard(
      reading: reading,
      cards: _cards,
      banks: _banks,
    );
    final msg = DetectedMessageModel(
      id: m.id,
      packageName: m.packageName,
      sender: m.sender,
      body: m.body,
      receivedAt: m.receivedAt,
      intent: reading.intent.name,
      bankKey: reading.bankKey,
      cardId: match.cardId,
      totalAmount: reading.total?.amount,
      totalStart: reading.total?.start,
      totalEnd: reading.total?.end,
      minAmount: reading.min?.amount,
      minStart: reading.min?.start,
      minEnd: reading.min?.end,
      dueDate: reading.dueDate?.date,
      dateStart: reading.dueDate?.start,
      dateEnd: reading.dueDate?.end,
      cardLast4: reading.card?.last4,
      cardStart: reading.card?.start,
      cardEnd: reading.card?.end,
      usedLearnedFormat: reading.usedLearnedFormat,
      note: match.cardId == null ? match.reason : '',
    );
    _assess(msg, cardReason: match.reason);
    return msg;
  }

  static final _fmtDate = DateFormat('d MMM yyyy');
  static String _money(double v) =>
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: v % 1 == 0 ? 0 : 2).format(v);

  /// Sets status + note for a message that has not been confirmed yet.
  void _assess(DetectedMessageModel msg, {String? cardReason}) {
    final payments = _payments;
    if (msg.isPayment) {
      if (msg.cardId == null) {
        msg
          ..status = DetectionStatus.review
          ..note = cardReason ?? 'Which card was paid?';
        return;
      }
      if (msg.totalAmount == null) {
        msg
          ..status = DetectionStatus.review
          ..note = 'Amount not found. Tap it in the message.';
        return;
      }
      final open = BillMatcher.findOpenBill(
        payments: payments,
        cardId: msg.cardId!,
      );
      if (open == null) {
        msg
          ..status = DetectionStatus.info
          ..note = 'No open bill for this card';
        return;
      }
      final left = BillMatcher.outstanding(open) - msg.totalAmount!;
      msg
        ..status = DetectionStatus.review
        ..note =
            left > 0.009
                ? 'Partial payment · ${_money(left)} will be left'
                : 'Pays the bill in full';
      return;
    }

    if (msg.cardId != null && msg.dueDate != null) {
      final same = BillMatcher.findSameCycle(
        payments: payments,
        cardId: msg.cardId!,
        dueDate: msg.dueDate!,
      );
      if (same != null) {
        msg
          ..status = DetectionStatus.reminder
          ..note =
              same.isPaid
                  ? 'This cycle is already paid'
                  : 'Already tracked · due ${_fmtDate.format(same.dueDate.toLocal())}';
        return;
      }
    }
    msg.status = DetectionStatus.review;
    if (msg.cardId == null) {
      msg.note = cardReason ?? 'Which card?';
    } else if (msg.totalAmount == null) {
      msg.note = 'Amount not found. Tap it in the message.';
    } else if (msg.dueDate == null) {
      msg.note = 'Due date not found. Tap it in the message.';
    } else {
      msg.note = 'Ready to add';
    }
  }

  Future<void> _prune() async {
    final box = BillDetectionStorage.messages;
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 90));
    final old =
        box.values
            .where(
              (m) =>
                  !m.needsReview &&
                  m.receivedAt.isBefore(cutoff),
            )
            .map((m) => m.id)
            .toList();
    await box.deleteAll(old);
  }

  Future<void> _updateNativeNotification() async {
    final pending =
        BillDetectionStorage.messages.values.any((m) => m.needsReview);
    if (!pending) await NotificationListenerChannel.cancelBillNotification();
  }

  // ---------------------------------------------------------------- Actions

  /// Confirms a detected message. Returns a short result for a snackbar.
  Future<String> confirm(
    DetectedMessageModel msg, {
    TaughtAnchors taught = const {},
    bool remember = true,
  }) async {
    if (remember && taught.isNotEmpty && msg.bankKey != null) {
      await _learn(msg.bankKey!, taught);
    }
    final payments = _payments;
    final paymentNotifier = _ref.read(paymentProvider.notifier);
    String result;

    if (msg.isPayment) {
      final open = BillMatcher.findOpenBill(
        payments: payments,
        cardId: msg.cardId!,
      );
      if (open == null) {
        msg
          ..status = DetectionStatus.info
          ..note = 'No open bill for this card';
        result = 'No open bill found for this card';
      } else {
        msg
          ..undoPaidAmount = open.paidAmount
          ..undoDueAmount = open.dueAmount
          ..undoIsPaid = open.isPaid
          ..undoPaymentDate = open.paymentDate;
        final updated = await paymentNotifier.recordDetectedPayment(
          open.id,
          msg.totalAmount!,
          paymentDate: msg.receivedAt,
        );
        msg.paymentId = open.id;
        final left = updated.remainingAmount;
        if (left <= 0.009) {
          // Bill settled: move the card to its next billing cycle, exactly as
          // logging a full payment manually does.
          await _updateCard(msg, (c) => c.advanceToNextCycle());
        }
        if (left > 0.009) {
          msg
            ..status = DetectionStatus.partial
            ..note = '${_money(left)} still due';
          result = 'Partial payment recorded · ${_money(left)} left';
        } else {
          msg
            ..status = DetectionStatus.paid
            ..note = '';
          result = 'Bill marked paid';
        }
      }
    } else {
      final same = BillMatcher.findSameCycle(
        payments: payments,
        cardId: msg.cardId!,
        dueDate: msg.dueDate!,
      );
      if (same != null) {
        msg
          ..status = DetectionStatus.reminder
          ..note =
              'Already tracked · due ${_fmtDate.format(same.dueDate.toLocal())}';
        result = 'This bill is already in your dues';
      } else {
        final total = msg.totalAmount!;
        final min = msg.minAmount;
        final payment = PaymentModel(
          userId: _ref.read(settingsProvider).userId,
          cardId: msg.cardId!,
          dueAmount: total,
          statementAmount: total,
          minimumDueAmount: (min != null && min <= total) ? min : null,
          dueDate: msg.dueDate!,
        );
        await paymentNotifier.save(payment);

        // Align the card's cycle with the statement, like adding a due
        // manually: only when this is the card's only open bill. The bank's
        // due date is authoritative; the billing date follows from the
        // card's grace period (getNextDueDate re-derives due from billing).
        final otherOpen = _payments.any(
          (p) => p.cardId == msg.cardId && !p.isPaid && p.id != payment.id,
        );
        if (!otherOpen) {
          final due = msg.dueDate!;
          final localDue = DateTime(due.year, due.month, due.day);
          await _updateCard(
            msg,
            (c) => c.copyWith(
              dueDate: localDue,
              billingDate: localDue.subtract(
                Duration(days: c.dueGracePeriodDays),
              ),
              updatedAt: DateTime.now().toUtc(),
              syncPending: true,
            ),
          );
        }
        msg
          ..paymentId = payment.id
          ..status = DetectionStatus.added
          ..note = '';
        result = 'Added ${_money(total)} due';
      }
    }
    await msg.save();
    await _updateNativeNotification();
    return result;
  }

  /// Changes the message's card and remembers its previous cycle dates so
  /// [undo] can put them back.
  Future<void> _updateCard(
    DetectedMessageModel msg,
    CreditCardModel Function(CreditCardModel) change,
  ) async {
    final id = msg.cardId;
    if (id == null) return;
    final card = CreditCardStorage.getBox().get(id);
    if (card == null) return;
    msg
      ..undoCardBillingDate = card.billingDate
      ..undoCardDueDate = card.dueDate;
    await _ref.read(creditCardProvider.notifier).save(change(card));
  }

  Future<void> _restoreCard(DetectedMessageModel msg) async {
    final billing = msg.undoCardBillingDate;
    final due = msg.undoCardDueDate;
    final id = msg.cardId;
    if (billing != null && due != null && id != null) {
      final card = CreditCardStorage.getBox().get(id);
      if (card != null) {
        await _ref
            .read(creditCardProvider.notifier)
            .save(
              card.copyWith(
                billingDate: billing,
                dueDate: due,
                updatedAt: DateTime.now().toUtc(),
                syncPending: true,
              ),
            );
      }
    }
    msg
      ..undoCardBillingDate = null
      ..undoCardDueDate = null;
  }

  Future<void> undo(DetectedMessageModel msg) async {
    await _restoreCard(msg);
    final notifier = _ref.read(paymentProvider.notifier);
    final id = msg.paymentId;
    if (id != null) {
      if (msg.status == DetectionStatus.added) {
        if (PaymentStorage.getBox().containsKey(id)) await notifier.delete(id);
      } else if (msg.status == DetectionStatus.paid ||
          msg.status == DetectionStatus.partial) {
        final p = PaymentStorage.getBox().get(id);
        if (p != null) {
          await notifier.restore(
            PaymentModel(
              id: p.id,
              userId: p.userId,
              cardId: p.cardId,
              dueAmount: msg.undoDueAmount ?? p.dueAmount,
              paymentDate: msg.undoPaymentDate,
              isPaid: msg.undoIsPaid ?? false,
              createdAt: p.createdAt,
              minimumDueAmount: p.minimumDueAmount,
              paidAmount: msg.undoPaidAmount ?? 0,
              dueDate: p.dueDate,
              statementAmount: p.statementAmount,
            ),
          );
        }
      }
    }
    msg
      ..paymentId = null
      ..undoPaidAmount = null
      ..undoDueAmount = null
      ..undoIsPaid = null
      ..undoPaymentDate = null;
    _assess(msg);
    await msg.save();
  }

  Future<void> dismiss(DetectedMessageModel msg) async {
    msg.status = DetectionStatus.dismissed;
    await msg.save();
    await _updateNativeNotification();
  }

  Future<void> restoreDismissed(DetectedMessageModel msg) async {
    _assess(msg);
    await msg.save();
  }

  /// Re-runs card/duplicate checks after the user edited fields in review.
  void reassess(DetectedMessageModel msg) => _assess(msg);

  Future<void> _learn(String bankKey, TaughtAnchors taught) async {
    final box = BillDetectionStorage.formats;
    final f = box.get(bankKey) ?? LearnedFormatModel(bankKey: bankKey);
    if (taught['total'] != null) f.totalAnchor = taught['total'];
    if (taught['min'] != null) f.minAnchor = taught['min'];
    if (taught['date'] != null) f.dateAnchor = taught['date'];
    if (taught['card'] != null) f.cardAnchor = taught['card'];
    f.learnedAt = DateTime.now().toUtc();
    await box.put(bankKey, f);
  }

  Future<void> forgetFormat(String bankKey) =>
      BillDetectionStorage.formats.delete(bankKey);
}
