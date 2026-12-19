import 'package:hive/hive.dart';

part 'detected_message_model.g.dart';

/// Lifecycle of a detected bank message.
///
/// Stored as a string so new states can be added without a Hive adapter.
class DetectionStatus {
  DetectionStatus._();

  /// Waiting for the user to confirm (every bill and payment starts here).
  static const review = 'review';

  /// A due was created from this message.
  static const added = 'added';

  /// The bill was paid in full by this payment.
  static const paid = 'paid';

  /// Part of the bill was paid by this payment.
  static const partial = 'partial';

  /// A reminder for a bill that is already tracked; nothing was created.
  static const reminder = 'reminder';

  /// Informational only (e.g. a payment with no open bill).
  static const info = 'info';

  /// Dismissed by an older version; shown with the skipped messages.
  static const dismissed = 'dismissed';

  /// Looks like a spend, offer or refund, or the user said it is not a bill.
  /// Kept for a few days so it can be recovered.
  static const skipped = 'skipped';

  /// The same payment already arrived from another app (bank SMS, CRED,
  /// Google Pay…). Kept so the user can see it, never applied twice.
  static const duplicate = 'duplicate';
}

/// One bank SMS / app notification that looked like a bill or payment.
/// Replaces the old RawNotificationModel + NotificationLogModel pair.
@HiveType(typeId: 35)
class DetectedMessageModel extends HiveObject {
  @HiveField(0, defaultValue: '')
  String id;

  @HiveField(1, defaultValue: '')
  String packageName;

  /// Notification title: the SMS sender (e.g. "VM-HDFCBK") or app title.
  @HiveField(2, defaultValue: '')
  String sender;

  @HiveField(3, defaultValue: '')
  String body;

  @HiveField(4)
  DateTime receivedAt;

  /// BillIntent name: statement, reminder or payment.
  @HiveField(5, defaultValue: 'statement')
  String intent;

  /// One of [DetectionStatus].
  @HiveField(6, defaultValue: DetectionStatus.review)
  String status;

  @HiveField(7)
  String? bankKey;

  @HiveField(8)
  String? cardId;

  @HiveField(9)
  double? totalAmount;
  @HiveField(10)
  int? totalStart;
  @HiveField(11)
  int? totalEnd;

  @HiveField(12)
  double? minAmount;
  @HiveField(13)
  int? minStart;
  @HiveField(14)
  int? minEnd;

  /// Due date for bills; the date it was paid for payments.
  @HiveField(15)
  DateTime? dueDate;
  @HiveField(16)
  int? dateStart;
  @HiveField(17)
  int? dateEnd;

  @HiveField(18)
  String? cardLast4;
  @HiveField(19)
  int? cardStart;
  @HiveField(20)
  int? cardEnd;

  /// Short explanation shown under the item ("Which card?", "Already tracked").
  @HiveField(21, defaultValue: '')
  String note;

  /// The PaymentModel created or updated when the user confirmed.
  @HiveField(22)
  String? paymentId;

  // Field 23 is retired (learned formats); do not reuse it.

  // Snapshot of the bill before a payment was applied, for Undo.
  @HiveField(24)
  double? undoPaidAmount;
  @HiveField(25)
  double? undoDueAmount;
  @HiveField(26)
  bool? undoIsPaid;
  @HiveField(27)
  DateTime? undoPaymentDate;

  // The card's cycle dates before confirming changed them, for Undo.
  @HiveField(28)
  DateTime? undoCardBillingDate;
  @HiveField(29)
  DateTime? undoCardDueDate;

  /// The user said this is a separate payment, not a duplicate.
  @HiveField(30, defaultValue: false)
  bool notDuplicate;

  /// Comma-separated fields the reader guessed ("total", "date"). Such a
  /// message is not offered as one-tap ready.
  @HiveField(31, defaultValue: '')
  String unsure;

  DetectedMessageModel({
    required this.id,
    required this.packageName,
    required this.sender,
    required this.body,
    required this.receivedAt,
    required this.intent,
    this.status = DetectionStatus.review,
    this.bankKey,
    this.cardId,
    this.totalAmount,
    this.totalStart,
    this.totalEnd,
    this.minAmount,
    this.minStart,
    this.minEnd,
    this.dueDate,
    this.dateStart,
    this.dateEnd,
    this.cardLast4,
    this.cardStart,
    this.cardEnd,
    this.note = '',
    this.paymentId,
    this.undoPaidAmount,
    this.undoDueAmount,
    this.undoIsPaid,
    this.undoPaymentDate,
    this.undoCardBillingDate,
    this.undoCardDueDate,
    this.notDuplicate = false,
    this.unsure = '',
  });

  bool get isPayment => intent == 'payment';
  bool get needsReview => status == DetectionStatus.review;

  /// Everything needed to confirm is filled in, and nothing was guessed.
  bool get isReady =>
      needsReview &&
      unsure.isEmpty &&
      cardId != null &&
      totalAmount != null &&
      (isPayment || dueDate != null);

  bool get isSkipped =>
      status == DetectionStatus.skipped || status == DetectionStatus.dismissed;
  bool get canUndo =>
      status == DetectionStatus.added ||
      status == DetectionStatus.paid ||
      status == DetectionStatus.partial;
}
