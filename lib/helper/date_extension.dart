import 'package:intl/intl.dart';

extension DateExtension on DateTime {
  /// The calendar day this instant falls on for the user (local midnight).
  ///
  /// Dates synced from the server are UTC instants: a 15th billing date in
  /// IST is stored as `14th 18:30Z`. Reading `day` off the UTC value gave the
  /// 14th, so every billing-cycle advance moved the statement day back by one.
  /// All calendar maths below goes through this.
  DateTime get calendarDate {
    final local = toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// Same day-of-month in the next month (statement dates are fixed in India:
  /// a 15th billing date stays the 15th). Clamped to the last day for short
  /// months, e.g. Jan 31 -> Feb 28.
  DateTime nextMonthlyCycleDate() => _shiftMonths(1);

  /// Same day-of-month in the previous month (clamped like above).
  DateTime previousMonthlyCycleDate() => _shiftMonths(-1);

  DateTime _shiftMonths(int delta) {
    final date = calendarDate;
    final firstOfTarget = DateTime(date.year, date.month + delta, 1);
    final daysInTarget =
        DateTime(firstOfTarget.year, firstOfTarget.month + 1, 0).day;
    final day = date.day > daysInTarget ? daysInTarget : date.day;
    return DateTime(firstOfTarget.year, firstOfTarget.month, day);
  }

  /// Due date = billing date + grace days, counted in calendar days, so it
  /// moves with the length of the month while the billing day stays fixed.
  DateTime dueDateFromBillingGrace(int graceDays) {
    final date = calendarDate;
    return DateTime(date.year, date.month, date.day + graceDays);
  }

  /// Whole calendar days from [other] to this date, in the user's time zone.
  int differenceInDaysCeil(DateTime other) {
    final a = calendarDate;
    final b = other.calendarDate;
    return DateTime.utc(
      a.year,
      a.month,
      a.day,
    ).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
  }

  // Format date using intl package
  String formatDate({String format = 'MMM d, yyyy'}) {
    return DateFormat(format).format(this);
  }
}
