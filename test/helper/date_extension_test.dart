import 'package:card_nudge/helper/date_extension.dart';
import 'package:flutter_test/flutter_test.dart';

/// The same calendar day as an instant the server hands back: local midnight
/// converted to UTC (e.g. 15th 00:00 IST -> 14th 18:30Z).
DateTime asServerUtc(int y, int m, int d) => DateTime(y, m, d).toUtc();

void main() {
  group('billing cycle keeps a fixed statement day', () {
    test('a 15th billing date stays on the 15th for a whole year', () {
      var billing = DateTime(2026, 1, 15);
      for (var i = 0; i < 12; i++) {
        billing = billing.nextMonthlyCycleDate();
        expect(billing.day, 15, reason: 'after ${i + 1} cycles');
      }
      expect(billing, DateTime(2027, 1, 15));
    });

    test('does not drift when the billing date came from the server as UTC',
        () {
      // This is what used to happen: reading `day` off 14th 18:30Z (IST)
      // moved the statement day back one day per cycle.
      var billing = asServerUtc(2026, 3, 15);
      for (var i = 0; i < 6; i++) {
        billing = billing.nextMonthlyCycleDate();
        expect(billing.day, 15);
      }
      expect(billing.month, 9);
    });

    test('clamps to the end of short months', () {
      expect(DateTime(2026, 1, 31).nextMonthlyCycleDate(), DateTime(2026, 2, 28));
      expect(DateTime(2028, 1, 31).nextMonthlyCycleDate(), DateTime(2028, 2, 29));
      expect(DateTime(2026, 3, 31).previousMonthlyCycleDate(), DateTime(2026, 2, 28));
    });

    test('rolls over the year in both directions', () {
      expect(DateTime(2026, 12, 15).nextMonthlyCycleDate(), DateTime(2027, 1, 15));
      expect(DateTime(2026, 1, 15).previousMonthlyCycleDate(), DateTime(2025, 12, 15));
    });

    test('next then previous returns the same day', () {
      final billing = asServerUtc(2026, 6, 15);
      expect(
        billing.nextMonthlyCycleDate().previousMonthlyCycleDate(),
        DateTime(2026, 6, 15),
      );
    });
  });

  group('due date follows the grace period', () {
    test('is billing date + grace days, so it varies with month length', () {
      // 15th + 20 days lands on a different day depending on the month.
      expect(DateTime(2026, 1, 15).dueDateFromBillingGrace(20), DateTime(2026, 2, 4));
      expect(DateTime(2026, 2, 15).dueDateFromBillingGrace(20), DateTime(2026, 3, 7));
      expect(DateTime(2026, 4, 15).dueDateFromBillingGrace(20), DateTime(2026, 5, 5));
    });

    test('is counted from the local calendar day for UTC inputs', () {
      expect(
        asServerUtc(2026, 1, 15).dueDateFromBillingGrace(20),
        DateTime(2026, 2, 4),
      );
    });
  });

  group('differenceInDaysCeil', () {
    test('compares calendar days regardless of UTC / local mix', () {
      expect(asServerUtc(2026, 5, 15).differenceInDaysCeil(DateTime(2026, 5, 15)), 0);
      expect(DateTime(2026, 5, 20).differenceInDaysCeil(asServerUtc(2026, 5, 15)), 5);
      expect(DateTime(2026, 5, 15, 23, 59).differenceInDaysCeil(DateTime(2026, 5, 16)), -1);
    });
  });
}
