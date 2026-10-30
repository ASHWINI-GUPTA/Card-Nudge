import 'package:hive/hive.dart';

part 'credit_card_summary_model.g.dart';

@HiveType(typeId: 7)
class CreditCardSummaryModel extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String cardId;

  @HiveField(2)
  String markdownSummary;

  @HiveField(3)
  DateTime createdAt;

  @HiveField(4)
  DateTime updatedAt;

  @HiveField(5)
  int status;

  @HiveField(6, defaultValue: false)
  bool userLiked;

  @HiveField(7, defaultValue: false)
  bool userDisliked;

  @HiveField(8, defaultValue: null)
  DateTime? feedbackAt;

  @HiveField(9, defaultValue: false)
  bool syncPending;

  CreditCardSummaryModel({
    required this.id,
    required this.cardId,
    required this.markdownSummary,
    required this.createdAt,
    required this.updatedAt,
    required this.status,
    this.userLiked = false,
    this.userDisliked = false,
    this.feedbackAt,
    this.syncPending = false,
  });

  CreditCardSummaryModel copyWith({
    String? id,
    String? cardId,
    String? markdownSummary,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? status,
    bool? userLiked,
    bool? userDisliked,
    DateTime? feedbackAt,
    bool? syncPending,
  }) {
    return CreditCardSummaryModel(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      markdownSummary: markdownSummary ?? this.markdownSummary,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      status: status ?? this.status,
      userLiked: userLiked ?? this.userLiked,
      userDisliked: userDisliked ?? this.userDisliked,
      feedbackAt: feedbackAt ?? this.feedbackAt,
      syncPending: syncPending ?? this.syncPending,
    );
  }
}
