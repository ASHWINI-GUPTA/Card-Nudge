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

  /// The user dismissed it.
  static const dismissed = 'dismissed';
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

  @HiveField(23, defaultValue: false)
  bool usedLearnedFormat;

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
    this.usedLearnedFormat = false,
    this.undoPaidAmount,
    this.undoDueAmount,
    this.undoIsPaid,
    this.undoPaymentDate,
    this.undoCardBillingDate,
    this.undoCardDueDate,
  });

  bool get isPayment => intent == 'payment';
  bool get needsReview => status == DetectionStatus.review;
  bool get canUndo =>
      status == DetectionStatus.added ||
      status == DetectionStatus.paid ||
      status == DetectionStatus.partial;
}
