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
    'Axis: no currency symbol',
    'BZ-AXISBK',
    'AXIS BANK: Card no. XX4455 statement ready. Amount due 3,250.00 / min 162.50 by 05/12/2026. Ignore if paid.',
    BillIntent.statement,
    bank: 'axis', total: 3250, min: 162.5, due: DateTime.utc(2026, 12, 5), last4: '4455',
  ),
  // ---- User-reported statement templates
  _Case(
    'PNB statement, unmasked card number',
    'VM-PNBSMS',
    'Your PNB Card Statement for 1818 with Total Due of Rs. 2446 and Min Due of Rs. 123 due on 06-DEC-2026 has been sent. Please pay your dues on time to avoid additional charges. -PNB',
    BillIntent.statement,
    bank: 'pnb', total: 2446, min: 123, due: DateTime.utc(2026, 12, 6), last4: '1818',
  ),
  _Case(
    'SBI e-statement, only 2 card digits',
    'AD-SBICRD',
    'E-statement of SBI Credit Card ending XX65 dated 13/11/2026 has been mailed. If not received, SMS ENRS to 5676791. Total Amt Due Rs 17494; Min Amt Due Rs 6042; Payable by 03/12/2026. Click https://sbicard.com/quickpaynet to pay your bill',
    BillIntent.statement,
    bank: 'sbi', total: 17494, min: 6042, due: DateTime.utc(2026, 12, 3), last4: '65',
  ),
  // ---- Payment phrasings that used to be missed
  _Case(
    'Google Pay: paid to credit card',
    'Google Pay',
    '₹5,000 paid to HDFC Bank Credit Card XX1234 using UPI. UPI Ref 6312xxxx',
    BillIntent.payment,
    bank: 'hdfc', total: 5000, last4: '1234',
  ),
  _Case(
    'CRED: dotted mask',
    'CRED',
    'Payment of ₹15,432.50 for HDFC Bank card ••1234 was successful',
    BillIntent.payment,
    bank: 'hdfc', total: 15432.5, last4: '1234',
  ),
  _Case(
    'HDFC: payment processed',
    'AX-HDFCBK',
    'HDFC Bank: Your payment of Rs.5,000.00 towards Credit Card XX1234 has been processed.',
    BillIntent.payment,
    bank: 'hdfc', total: 5000, last4: '1234',
  ),
  _Case(
    'SBI: received towards card, with outstanding and limit',
    'AD-SBICRD',
    'We have received Rs.5,000.00 towards your SBI Credit Card ending 5678. Total outstanding Rs.12,345.00. Available limit Rs.87,655.00.',
    BillIntent.payment,
    bank: 'sbi', total: 5000, last4: '5678',
  ),
  _Case(
    'SBI: available limit listed first',
    'AD-SBICRD',
    'Avl limit Rs.92,000.00. Payment of Rs.8,000.00 credited to your SBI Card ending 5678.',
    BillIntent.payment,
    bank: 'sbi', total: 8000, last4: '5678',
  ),
  _Case(
    'ICICI: credited to your card',
    'JD-ICICIB',
    'Dear Customer, INR 6,120.00 has been credited to your ICICI Bank Credit Card XX4321 on 12-Nov-26.',
    BillIntent.payment,
    bank: 'icici', total: 6120, last4: '4321',
  ),
  _Case(
    'Axis: star mask',
    'BZ-AXISBK',
    'Payment of INR 3,250.00 received on Axis Bank Credit Card *4455. Thank you.',
    BillIntent.payment,
    bank: 'axis', total: 3250, last4: '4455',
  ),
  _Case(
    'Kotak: thank you for the payment',
    'AX-KOTAKB',
    'Thank you for the payment of Rs.4,500.00 on your Kotak Credit Card XX7788.',
    BillIntent.payment,
    bank: 'kotak', total: 4500, last4: '7788',
  ),
];

/// Kept aside (recoverable), never offered as a bill.
final _skipped = <String, SkipReason>{
  'Rs.1,250.00 spent on your ICICI Bank Credit Card XX4321 at SWIGGY on 09-11-2026.':
      SkipReason.spend,
  'Rs.320.00 paid to SWIGGY using your HDFC Bank Credit Card XX1234.':
      SkipReason.spend,
  'Get 10% cashback on your SBI Card this festive season! T&C apply.':
      SkipReason.offer,
  'Your HDFC Bank Credit Card is pre-approved for a limit upgrade. Upgrade now.':
      SkipReason.offer,
  'Convert your Axis Bank Credit Card dues to EMI today.': SkipReason.offer,
  'Refund of Rs.499.00 credited to your HDFC Bank Credit Card XX1234.':
      SkipReason.refund,
  'Your payment of Rs 2,000 on HDFC Bank Credit Card XX1234 was unsuccessful.':
      SkipReason.failed,
};

/// Never stored at all.
const _ignored = <String>[
  '482913 is your OTP for txn of Rs 2,000.00 at AMAZON on HDFC Bank Card XX1234. Do not share.',
  'bro did you pay the 11000 bill yet?',
  'Your HDFC Bank A/c XX9911 is credited with Rs 50,000.00 salary.',
  'Your HDFC Bank loan EMI of Rs 9,000 is due on 05-12-2026.',
  'Your electricity bill of Rs 900 is due tomorrow.',
];

/// Wordings the template-based reader dropped (docs/bill_detection_v3.html).
final _previouslyDropped = <String, (double, DateTime)>{
  'HDFC Bank Credit Card XX1234 Statement: Total due Rs.12,450.00, Min due Rs.620 pay by 28-12-2026. Never share OTP with anyone.':
      (12450, DateTime.utc(2026, 12, 28)),
  'ICICI Bank Credit Card XX9001 statement is generated. Total Amt Due Rs 8,300, due on 25-Dec-26. Check EMI offers on iMobile.':
      (8300, DateTime.utc(2026, 12, 25)),
  'Your Axis Bank Credit Card XX4455 statement: Amount due INR 5,210 by 22-12-26. Cashback earned INR 120.':
      (5210, DateTime.utc(2026, 12, 22)),
  'Your SBI statement for A/c XX7788 is ready. TAD Rs 9,000, MAD Rs 450, pay by 20/12/2026.':
      (9000, DateTime.utc(2026, 12, 20)),
  'Your OneCard bill of Rs 3,400 is due on 18 Dec.':
      (3400, DateTime.utc(2026, 12, 18)),
  'Total outstanding on your RBL Credit Card ending 2211 is Rs 4,999. Kindly clear it before 19-12-2026.':
      (4999, DateTime.utc(2026, 12, 19)),
  'Kotak Credit Card x3030: bill of Rs 2,100 payable by Dec 24, 2026.':
      (2100, DateTime.utc(2026, 12, 24)),
  'AU Bank Credit Card XX1111 amount due Rs 1,500 due date 2026-12-24.':
      (1500, DateTime.utc(2026, 12, 24)),
  'Your IDFC FIRST Credit Card XX5566 bill is ready. Amount: Rs 7,700. Last date: 21-12-2026.':
      (7700, DateTime.utc(2026, 12, 21)),
};

BillReading _read(String body, {String sender = 'VM-TEST'}) =>
    BillReader.read(sender: sender, body: body, now: _now);

void main() {
  group('BillReader corpus', () {
    for (final c in _cases) {
      test(c.name, () {
        final r = BillReader.read(sender: c.sender, body: c.body, now: _now);
        expect(r.intent, c.intent, reason: 'intent');
        expect(r.skip, isNull, reason: 'skip');
        expect(r.bankKey, c.bank, reason: 'bank');
        expect(r.total?.amount, c.total, reason: 'total');
        if (c.min != null) expect(r.min?.amount, c.min, reason: 'min');
        if (c.due != null) expect(r.dueDate?.date, c.due, reason: 'due date');
        expect(r.card?.last4, c.last4, reason: 'card');
      });
    }
  });

  group('Previously dropped wordings are ready to add', () {
    _previouslyDropped.forEach((body, expected) {
      test(body.substring(0, 40), () {
        final r = _read(body);
        expect(r.intent, isNot(BillIntent.ignore));
        expect(r.skip, isNull);
        expect(r.total?.amount, expected.$1);
        expect(r.dueDate?.date, expected.$2);
        expect(r.totalUnsure, isFalse);
        expect(r.dateUnsure, isFalse);
      });
    });
  });

  group('Partly readable messages still go to review', () {
    test('nothing to read', () {
      final r = _read(
        'Your card statement is ready. Log in to view your dues.',
        sender: 'VM-FEDBNK',
      );
      expect(r.intent, BillIntent.statement);
      expect(r.skip, isNull);
      expect(r.total, isNull);
      expect(r.dueDate, isNull);
    });

    test('a statement date is not used as the due date', () {
      const body =
          'Total outstanding on your RBL Credit Card ending 2211 is Rs 4,999. '
          'Min Rs 250. Statement dated 01-11-2026. Clear it within 18 days.';
      final r = _read(body);
      expect(r.total?.amount, 4999);
      expect(r.min?.amount, 250);
      expect(r.dueDate, isNull);
      final options = BillReader.dates(body, _now);
      expect(options.first.isStatementDate, isTrue);
      expect(options.last.relativeDays, 18);
      expect(options.last.date, DateTime.utc(2026, 11, 28));
    });

    test('several unlabelled amounts are marked unsure', () {
      final r = _read('Card bill: Rs 900 and Rs 400. Please pay.');
      expect(r.total?.amount, 900);
      expect(r.totalUnsure, isTrue);
    });
  });

  group('BillReader skipped', () {
    _skipped.forEach((body, reason) {
      test('${reason.name}: ${body.substring(0, 30)}…', () {
        final r = _read(body, sender: 'AX-HDFCBK');
        expect(r.intent, isNot(BillIntent.ignore));
        expect(r.skip, reason);
      });
    });
  });

  group('BillReader ignored', () {
    for (final body in _ignored) {
      test(body.substring(0, 30), () {
        // A bank's own sender id only for the bank's messages.
        final sender = body.contains('HDFC') ? 'AX-HDFCBK' : 'Rahul';
        expect(_read(body, sender: sender).intent, BillIntent.ignore);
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

  test('amounts skips dates, card digits and reference numbers', () {
    final values = BillReader.amounts(
      'Card XX1234: total due 2446 by 06-12-2026. SMS ENRS to 5676791.',
    ).map((a) => a.value);
    expect(values, [2446]);
  });

  test('parseAmount normalises Indian formats', () {
    expect(BillReader.parseAmount('INR 11,000.00'), 11000);
    expect(BillReader.parseAmount('Rs.1,23,456.5'), 123456.5);
    expect(BillReader.parseAmount('3,250.00.'), 3250);
    expect(BillReader.parseAmount('abc'), isNull);
  });
}
