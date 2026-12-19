import 'package:card_nudge/helper/date_extension.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'payment_model.g.dart';

/// Represents a payment due for a specific credit card in a billing cycle.
/// Stored locally via Hive and synchronized with the remote Supabase database.
@HiveType(typeId: 3)
class PaymentModel extends HiveObject {
  @HiveField(0, defaultValue: '')
  String id;

  @HiveField(1, defaultValue: '')
  String userId;

  @HiveField(2, defaultValue: '')
  String cardId;

  @HiveField(3, defaultValue: 0.0)
  double dueAmount;

  @HiveField(4, defaultValue: null)
  DateTime? paymentDate;

  @HiveField(5, defaultValue: false)
  bool isPaid;

  @HiveField(6)
  DateTime createdAt;

  @HiveField(7)
  DateTime updatedAt;

  @HiveField(8, defaultValue: null)
  double? minimumDueAmount;

  @HiveField(9, defaultValue: 0.0)
  double paidAmount;

  @HiveField(10)
  DateTime dueDate;

  @HiveField(11, defaultValue: 0.0)
  double statementAmount;

  @HiveField(12, defaultValue: true)
  bool syncPending;

  PaymentModel({
    String? id,
    required this.userId,
    required this.cardId,
    required this.dueAmount,
    DateTime? paymentDate,
    this.isPaid = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.minimumDueAmount,
    this.paidAmount = 0.0,
    required DateTime dueDate,
    double? statementAmount,
    this.syncPending = true,
  }) : id = id ?? const Uuid().v4(),
       // Synced values arrive as UTC instants (a 15th in IST is `14th
       // 18:30Z`). Screens read year/month/day, so hold it in local time.
       dueDate = dueDate.toLocal(),
       createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? DateTime.now()).toUtc(),
       statementAmount = statementAmount ?? dueAmount,
       paymentDate = paymentDate?.toUtc();

  PaymentModel copyWith({
    String? cardId,
    double? dueAmount,
    DateTime? paymentDate,
    bool? isPaid,
    double? minimumDueAmount,
    double? paidAmount,
    DateTime? dueDate,
    double? statementAmount,
    bool? syncPending,
    DateTime? updatedAt,
  }) {
    return PaymentModel(
      id: id,
      cardId: cardId ?? this.cardId,
      dueAmount: dueAmount ?? this.dueAmount,
      paymentDate: paymentDate?.toUtc() ?? this.paymentDate,
      isPaid: isPaid ?? this.isPaid,
      createdAt: createdAt,
      updatedAt: updatedAt?.toUtc() ?? DateTime.now().toUtc(),
      minimumDueAmount: minimumDueAmount ?? this.minimumDueAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      dueDate: dueDate ?? this.dueDate,
      statementAmount: statementAmount ?? this.statementAmount,
      userId: this.userId,
      syncPending: syncPending ?? this.syncPending,
    );
  }

  bool get isOverdue => !isPaid && dueDate.isBefore(DateTime.now());
  bool get isPartiallyPaid => remainingAmount > 0;
  double get remainingAmount => statementAmount - paidAmount;
  bool get isNoPaymentRequired =>
      statementAmount == 0 && dueAmount == 0 && paidAmount == 0;

  bool get isdueDateInNext7Days =>
      dueDate.differenceInDaysCeil(DateTime.now()) >= 0 &&
      dueDate.differenceInDaysCeil(DateTime.now()) <= 7;

  /// Returns true if the payment was paid on a calendar day strictly after the due date.
  bool get isDelayed {
    if (!isPaid || isNoPaymentRequired || paymentDate == null) return false;
    final payLocal = paymentDate!.toLocal();
    final dueLocal = dueDate.toLocal();
    final payDateOnly = DateTime(payLocal.year, payLocal.month, payLocal.day);
    final dueDateOnly = DateTime(dueLocal.year, dueLocal.month, dueLocal.day);
    return payDateOnly.isAfter(dueDateOnly);
  }
}
