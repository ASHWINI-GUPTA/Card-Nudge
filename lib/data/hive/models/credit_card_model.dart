import 'package:card_nudge/helper/date_extension.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import '../../enums/card_type.dart';

part 'credit_card_model.g.dart';

/// Represents a user's credit card, including billing cycle, limits, and type.
/// Stored locally via Hive and synchronized with the remote Supabase database.
@HiveType(typeId: 2)
class CreditCardModel extends HiveObject {
  @HiveField(0, defaultValue: '')
  String id;

  @HiveField(1, defaultValue: '')
  String userId;

  @HiveField(2, defaultValue: '')
  String name;

  @HiveField(3, defaultValue: null)
  String? bankId;

  @HiveField(4, defaultValue: '')
  String last4Digits;

  @HiveField(5)
  DateTime billingDate;

  @HiveField(6)
  DateTime dueDate;

  @HiveField(7, defaultValue: CardType.Visa)
  CardType cardType;

  @HiveField(8, defaultValue: 0.0)
  double creditLimit;

  @HiveField(9, defaultValue: 0.0)
  double currentUtilization;

  @HiveField(10)
  DateTime createdAt;

  @HiveField(11)
  DateTime updatedAt;

  @HiveField(12, defaultValue: false)
  bool isArchived;

  @HiveField(13, defaultValue: false)
  bool isFavorite;

  @HiveField(14)
  bool syncPending;

  @HiveField(15, defaultValue: false)
  bool isAutoDebitEnabled;

  @HiveField(16, defaultValue: 20)
  int dueGracePeriodDays;

  CreditCardModel({
    String? id,
    required this.userId,
    required this.name,
    required String? bankId,
    required this.last4Digits,
    required this.billingDate,
    required this.dueDate,
    required this.cardType,
    required this.creditLimit,
    this.currentUtilization = 0.0,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.isArchived = false,
    this.isFavorite = false,
    this.syncPending = true,
    this.isAutoDebitEnabled = false,
    this.dueGracePeriodDays = 20,
    String? benefitSummary,
  }) : id = id ?? const Uuid().v4(),
       bankId = bankId,
       createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? DateTime.now()).toUtc();

  CreditCardModel copyWith({
    String? name,
    String? bankId,
    String? last4Digits,
    DateTime? billingDate,
    DateTime? dueDate,
    CardType? cardType,
    double? creditLimit,
    double? currentUtilization,
    bool? isArchived,
    bool? isFavorite,
    bool? syncPending,
    bool? isAutoDebitEnabled,
    int? dueGracePeriodDays,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CreditCardModel(
      id: id,
      userId: userId,
      name: name ?? this.name,
      bankId: bankId ?? this.bankId,
      last4Digits: last4Digits ?? this.last4Digits,
      billingDate: billingDate ?? this.billingDate,
      dueDate: dueDate ?? this.dueDate,
      cardType: cardType ?? this.cardType,
      creditLimit: creditLimit ?? this.creditLimit,
      currentUtilization: currentUtilization ?? this.currentUtilization,
      isArchived: isArchived ?? this.isArchived,
      isFavorite: isFavorite ?? this.isFavorite,
      syncPending: syncPending ?? this.syncPending,
      isAutoDebitEnabled: isAutoDebitEnabled ?? this.isAutoDebitEnabled,
      dueGracePeriodDays: dueGracePeriodDays ?? this.dueGracePeriodDays,
      createdAt: createdAt?.toUtc() ?? this.createdAt,
      updatedAt: updatedAt?.toUtc() ?? DateTime.now().toUtc(),
    );
  }

  CreditCardModel updateUtilization(double newUtilization) {
    return copyWith(currentUtilization: newUtilization);
  }

  bool get isDueIn7Days => dueDate.differenceInDaysCeil(DateTime.now()) <= 7;
  double get utilizationPercentage => (currentUtilization / creditLimit) * 100;

  CreditCardModel advanceToNextCycle() {
    final nextBillingDate = billingDate.nextMonthlyCycleDate();
    final nextDueDate = nextBillingDate.dueDateFromBillingGrace(
      dueGracePeriodDays,
    );
    return copyWith(
      billingDate: nextBillingDate,
      dueDate: nextDueDate,
      updatedAt: DateTime.now().toUtc(),
      syncPending: true,
    );
  }

  CreditCardModel revertToPreviousCycle() {
    final prevBillingDate = billingDate.previousMonthlyCycleDate();
    final prevDueDate = prevBillingDate.dueDateFromBillingGrace(
      dueGracePeriodDays,
    );
    return copyWith(
      billingDate: prevBillingDate,
      dueDate: prevDueDate,
      updatedAt: DateTime.now().toUtc(),
      syncPending: true,
    );
  }

  void _syncDates() {
    final calculatedDue = billingDate.dueDateFromBillingGrace(
      dueGracePeriodDays,
    );
    // Compare calendar days: a UTC due date from the server and the local
    // calculated one are the same day but never `==`, which re-flagged every
    // synced card as changed.
    if (dueDate.differenceInDaysCeil(calculatedDue) != 0) {
      dueDate = calculatedDue;
      updatedAt = DateTime.now().toUtc();
      syncPending = true;
    }
  }

  DateTime get getNextDueDate {
    _syncDates();
    return dueDate;
  }
}
