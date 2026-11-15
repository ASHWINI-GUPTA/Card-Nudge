import 'package:card_nudge/services/bill_detection/bill_reader.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fixture corpus: real-style Indian bank SMS. Add a case here whenever a
/// user reports a misread message.
class _Case {
  final String name;
  final String sender;
  final String body;
  final BillIntent intent;
  final String? bank;
  final double? total;
  final double? min;
  final DateTime? due;
  final String? last4;
  const _Case(
    this.name,
    this.sender,
    this.body,
    this.intent, {
    this.bank,
    this.total,
    this.min,
    this.due,
    this.last4,
  });
}

final _now = DateTime.utc(2026, 11, 10);

final _cases = <_Case>[
  _Case(
    'IDFC eStatement',
    'VM-IDFCFB',
    'The eStatement for your FIRST WOW! Credit Card XX0715 is here https://idfcfr.in/IDFCFB/x7 Payment Due by 01-12-2026 Min Due: INR 220.00 Total Due: INR 11,000.00 Click to pay: https://idfcfr.in/p IDFC FIRST Bank',
    BillIntent.statement,
    bank: 'idfc', total: 11000, min: 220, due: DateTime.utc(2026, 12, 1), last4: '0715',
  ),
  _Case(
    'IDFC TAD reminder',
    'VM-IDFCFB',
    'TAD of Rs.11000.00 is due on your IDFC FIRST Bank Credit Card XX0715 on 01 Nov 2026. Ensure linked A/c has funds for Auto Pay (MAD/TAD: Min/Total Amt Due). IDFC FIRST Bank',
    BillIntent.reminder,
    bank: 'idfc', total: 11000, due: DateTime.utc(2026, 11, 1), last4: '0715',
  ),
  _Case(
    'IDFC payment received',
    'VM-IDFCFB',
    'Payment of INR 11000.00 received on IDFC FIRST Bank Credit Card XX0715 on 01-11-2026',
    BillIntent.payment,
    bank: 'idfc', total: 11000, last4: '0715',
  ),
  _Case(
    'HDFC due',
    'AX-HDFCBK',
    'HDFC Bank: Your Credit Card XX1234 payment of Rs.15,432.50 is due on 15-Dec-2026. Min due: Rs.770.00. Pay now via NetBanking.',
    BillIntent.reminder,
    bank: 'hdfc', total: 15432.5, min: 770, due: DateTime.utc(2026, 12, 15), last4: '1234',
  ),
  _Case(
    'HDFC partial payment',
    'AX-HDFCBK',
    'HDFC Bank: Payment of Rs.10,000.00 received on your Credit Card XX1234 on 12-11-2026. Thank you.',
    BillIntent.payment,
    bank: 'hdfc', total: 10000, last4: '1234',
  ),
  _Case(
    'ICICI statement without card number',
    'JD-ICICIB',
    'ICICI Bank: Your credit card statement is generated. Total amount due Rs 6,120.00, minimum due Rs 310.00. Pay by 18-Dec-2026 to avoid charges.',
    BillIntent.statement,
    bank: 'icici', total: 6120, min: 310, due: DateTime.utc(2026, 12, 18),
  ),
  _Case(
    'SBI Card statement, card ending',
    'AD-SBICRD',
    'SBI Card: Statement generated for card ending 5678. Total Due: Rs 8,245.00. Min Due: Rs 412.25. Due Date: 20-Dec-2026.',
    BillIntent.statement,
    bank: 'sbi', total: 8245, min: 412.25, due: DateTime.utc(2026, 12, 20), last4: '5678',
  ),
  _Case(
    'Kotak statement with text date',
    'AX-KOTAKB',
    'Kotak Credit Card XX7788 statement: Total Amt Due Rs.4,500.00, Min Amt Due Rs.225.00. Pay by 22 Dec 2026.',
    BillIntent.statement,
    bank: 'kotak', total: 4500, min: 225, due: DateTime.utc(2026, 12, 22), last4: '7788',
  ),
  _Case(
    'Date without year is next occurrence',
    'VM-AUBANK',
    'AU Bank Credit Card x9988: Total due ₹3,000 by 5 Jan. Min due ₹150.',
    BillIntent.reminder,
    bank: 'au', total: 3000, min: 150, due: DateTime.utc(2027, 1, 5), last4: '9988',
  ),
  _Case(
    'CRED payment for HDFC',
    'CRED',
    'Your bill payment of Rs.15,432.50 towards HDFC Bank Credit Card XX1234 was successful.',
    BillIntent.payment,
    bank: 'hdfc', total: 15432.5, last4: '1234',
  ),
  _Case(
    'Axis odd format: no currency symbol (needs teaching)',
    'BZ-AXISBK',
    'AXIS BANK: Card no. XX4455 statement ready. Amount due 3,250.00 / min 162.50 by 05/12/2026. Ignore if paid.',
    BillIntent.statement,
    bank: 'axis', due: DateTime.utc(2026, 12, 5), last4: '4455',
  ),
];

final _noise = <String>[
  '482913 is your OTP for txn of Rs 2,000.00 at AMAZON on HDFC Bank Card XX1234. Do not share.',
  'Rs.1,250.00 spent on your ICICI Bank Credit Card XX4321 at SWIGGY on 09-11-2026.',
  'Get 10% cashback on your SBI Card this festive season! T&C apply.',
  'Your HDFC Bank Credit Card is pre-approved for a limit upgrade. Upgrade now.',
  'bro did you pay the 11000 bill yet?',
];

void main() {
  group('BillReader corpus', () {
    for (final c in _cases) {
      test(c.name, () {
        final r = BillReader.read(sender: c.sender, body: c.body, now: _now);
        expect(r.intent, c.intent, reason: 'intent');
        expect(r.bankKey, c.bank, reason: 'bank');
        expect(r.total?.amount, c.total, reason: 'total');
        if (c.min != null) expect(r.min?.amount, c.min, reason: 'min');
        if (c.due != null) expect(r.dueDate?.date, c.due, reason: 'due date');
        expect(r.card?.last4, c.last4, reason: 'card');
      });
    }
  });

  group('BillReader noise', () {
    for (final body in _noise) {
      test('ignores: ${body.substring(0, 30)}…', () {
        expect(
          BillReader.read(sender: 'AX-HDFCBK', body: body, now: _now).intent,
          BillIntent.ignore,
        );
      });
    }
  });

  group('Highlights point at the right text', () {
    test('ranges cover the values', () {
      final c = _cases.first;
      final r = BillReader.read(sender: c.sender, body: c.body, now: _now);
      expect(c.body.substring(r.total!.start, r.total!.end), '11,000.00');
      expect(c.body.substring(r.min!.start, r.min!.end), '220.00');
      expect(c.body.substring(r.dueDate!.start, r.dueDate!.end), '01-12-2026');
      expect(c.body.substring(r.card!.start, r.card!.end), '0715');
    });
  });

  group('Learned formats', () {
    const axis1 =
        'AXIS BANK: Card no. XX4455 statement ready. Amount due 3,250.00 / min 162.50 by 05/12/2026. Ignore if paid.';
    const axis2 =
        'AXIS BANK: Card no. XX4455 statement ready. Amount due 2,980.00 / min 149.00 by 05/01/2027. Ignore if paid.';

    test('anchorBefore captures the words before a tapped value', () {
      expect(BillReader.anchorBefore(axis1, axis1.indexOf('3,250.00')), 'amount due');
      expect(BillReader.anchorBefore(axis1, axis1.indexOf('162.50')), '/ min');
    });

    test('a taught format reads the next message', () {
      final anchors = LearnedAnchors(
        total: BillReader.anchorBefore(axis1, axis1.indexOf('3,250.00')),
        min: BillReader.anchorBefore(axis1, axis1.indexOf('162.50')),
      );
      final r = BillReader.read(
        sender: 'BZ-AXISBK',
        body: axis2,
        learnedFor: (k) => k == 'axis' ? anchors : null,
        now: _now,
      );
      expect(r.usedLearnedFormat, isTrue);
      expect(r.total?.amount, 2980);
      expect(r.min?.amount, 149);
      expect(r.dueDate?.date, DateTime.utc(2027, 1, 5));
    });

    test('dateAt parses a date spanning several words', () {
      const body = 'Pay by 22 Dec 2026 please';
      final d = BillReader.dateAt(body, body.indexOf('22'), now: _now);
      expect(d?.date, DateTime.utc(2026, 12, 22));
    });
  });

  test('parseAmount normalises Indian formats', () {
    expect(BillReader.parseAmount('INR 11,000.00'), 11000);
    expect(BillReader.parseAmount('Rs.1,23,456.5'), 123456.5);
    expect(BillReader.parseAmount('3,250.00.'), 3250);
    expect(BillReader.parseAmount('abc'), isNull);
  });
}
