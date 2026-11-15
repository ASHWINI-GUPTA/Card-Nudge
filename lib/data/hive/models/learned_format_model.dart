import 'package:hive/hive.dart';

import '../../../services/bill_detection/bill_reader.dart';

part 'learned_format_model.g.dart';

/// A bank message format learned from one user correction in the review
/// sheet. Holds only the words that precede each value; no personal data.
@HiveType(typeId: 36)
class LearnedFormatModel extends HiveObject {
  /// Bank key from [BillReader.bankAliases]; also the Hive key.
  @HiveField(0, defaultValue: '')
  String bankKey;

  @HiveField(1)
  String? totalAnchor;

  @HiveField(2)
  String? minAnchor;

  @HiveField(3)
  String? dateAnchor;

  @HiveField(4)
  String? cardAnchor;

  @HiveField(5)
  DateTime learnedAt;

  @HiveField(6, defaultValue: 0)
  int hitCount;

  LearnedFormatModel({
    required this.bankKey,
    this.totalAnchor,
    this.minAnchor,
    this.dateAnchor,
    this.cardAnchor,
    DateTime? learnedAt,
    this.hitCount = 0,
  }) : learnedAt = (learnedAt ?? DateTime.now()).toUtc();

  LearnedAnchors get anchors => LearnedAnchors(
    total: totalAnchor,
    min: minAnchor,
    date: dateAnchor,
    card: cardAnchor,
  );
}
