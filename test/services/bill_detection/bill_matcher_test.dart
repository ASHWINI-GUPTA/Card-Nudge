import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/detected_message_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/services/bill_detection/bill_matcher.dart';
import 'package:card_nudge/services/bill_detection/bill_reader.dart';
import 'package:flutter_test/flutter_test.dart';

CreditCardModel _card(String id, String name, String bankId, String last4) =>
    CreditCardModel(
      id: id,
      userId: 'u',
      name: name,
      bankId: bankId,
      last4Digits: last4,
      billingDate: DateTime.utc(2026, 11, 1),
      dueDate: DateTime.utc(2026, 11, 20),
      cardType: CardType.Visa,
      creditLimit: 100000,
    );

void main() {
  final banks = [
    BankModel(id: 'b-hdfc', userId: 'u', name: 'HDFC Bank'),
    BankModel(id: 'b-icici', userId: 'u', name: 'ICICI Bank'),
    BankModel(id: 'b-axis', userId: 'u', name: 'Axis Bank'),
  ];
  final cards = [
    _card('hdfc', 'Regalia', 'b-hdfc', '1234'),
    _card('icA', 'Amazon Pay', 'b-icici', '4321'),
    _card('icC', 'Coral', 'b-icici', '9012'),
    _card('axis', 'Flipkart', 'b-axis', '4455'),
  ];

  BillReading reading({String? bank, String? last4}) => BillReading(
    intent: BillIntent.statement,
    bankKey: bank,
    card: last4 == null ? null : FieldMatch(last4: last4, start: 0, end: 4),
  );

  group('matchCard', () {
    test('by last 4 digits', () {
      final m = BillMatcher.matchCard(reading: reading(last4: '1234'), cards: cards, banks: banks);
      expect(m.cardId, 'hdfc');
    });

    test('by bank when the user has a single card there', () {
      final m = BillMatcher.matchCard(reading: reading(bank: 'axis'), cards: cards, banks: banks);
      expect(m.cardId, 'axis');
    });

    test('asks when the bank has several cards', () {
      final m = BillMatcher.matchCard(reading: reading(bank: 'icici'), cards: cards, banks: banks);
      expect(m.cardId, isNull);
      expect(m.reason, contains('2 ICICI Bank cards'));
    });

    test('2 digits match a single card ending in them', () {
      final m = BillMatcher.matchCard(reading: reading(last4: '55'), cards: cards, banks: banks);
      expect(m.cardId, 'axis');
    });

    test('2 digits shared by several cards are narrowed by bank', () {
      final more = [...cards, _card('hdfc2', 'Millennia', 'b-hdfc', '7721')];
      final m = BillMatcher.matchCard(
        reading: reading(bank: 'icici', last4: '21'),
        cards: more,
        banks: banks,
      );
      expect(m.cardId, 'icA');
    });

    test('2 digits shared by several cards of unknown bank asks', () {
      final more = [...cards, _card('hdfc2', 'Millennia', 'b-hdfc', '7721')];
      final m = BillMatcher.matchCard(reading: reading(last4: '21'), cards: more, banks: banks);
      expect(m.cardId, isNull);
      expect(m.reason, contains('2 cards end in 21'));
    });

    test('unknown last 4 falls back to bank, then asks', () {
      final m = BillMatcher.matchCard(reading: reading(last4: '0000'), cards: cards, banks: banks);
      expect(m.cardId, isNull);
      expect(m.reason, contains('0000'));
    });
  });

  group('duplicate payments', () {
    DetectedMessageModel pay(
      String id, {
      String pkg = 'com.google.android.apps.messaging',
      String card = 'hdfc',
      double amount = 5000,
      int day = 12,
      String status = DetectionStatus.review,
    }) => DetectedMessageModel(
      id: id,
      packageName: pkg,
      sender: 'x',
      body: id,
      receivedAt: DateTime.utc(2026, 11, day, 10),
      intent: 'payment',
      cardId: card,
      totalAmount: amount,
    )..status = status;

    test('same card + amount already applied is a duplicate', () {
      final bank = pay('bank', status: DetectionStatus.paid);
      final cred = pay('cred', pkg: 'com.dreamplug.androidapp', day: 13);
      expect(BillMatcher.findDuplicatePayment(cred, [bank, cred])?.id, 'bank');
    });

    test('of two waiting copies only the later one is a duplicate', () {
      final first = pay('a', day: 12);
      final second = pay('b', day: 13);
      final all = [first, second];
      expect(BillMatcher.findDuplicatePayment(first, all), isNull);
      expect(BillMatcher.findDuplicatePayment(second, all)?.id, 'a');
    });

    test('different amount, card, or more than 3 days apart is not', () {
      final base = pay('base', status: DetectionStatus.paid);
      expect(BillMatcher.findDuplicatePayment(pay('amt', amount: 4999), [base]), isNull);
      expect(BillMatcher.findDuplicatePayment(pay('card', card: 'axis'), [base]), isNull);
      expect(BillMatcher.findDuplicatePayment(pay('late', day: 16), [base]), isNull);
    });

    test('dismissed copies and "not a duplicate" are ignored', () {
      final dismissed = pay('d', day: 11, status: DetectionStatus.dismissed);
      expect(BillMatcher.findDuplicatePayment(pay('x'), [dismissed]), isNull);
      final applied = pay('p', status: DetectionStatus.paid);
      final kept = pay('k', day: 13)..notDuplicate = true;
      expect(BillMatcher.findDuplicatePayment(kept, [applied]), isNull);
    });

    test('bodyKey ignores case and spacing', () {
      expect(
        BillMatcher.bodyKey('Payment  of Rs.5,000\nreceived'),
        BillMatcher.bodyKey('payment of rs.5,000 received '),
      );
    });
  });

  group('cycles and payments', () {
    final unpaid = PaymentModel(
      id: 'p1',
      userId: 'u',
      cardId: 'hdfc',
      dueAmount: 15432.5,
      dueDate: DateTime.utc(2026, 12, 15),
    );

    test('a reminder within ±15 days is the same cycle', () {
      expect(
        BillMatcher.findSameCycle(payments: [unpaid], cardId: 'hdfc', dueDate: DateTime.utc(2026, 12, 10)),
        isNotNull,
      );
      expect(
        BillMatcher.findSameCycle(payments: [unpaid], cardId: 'hdfc', dueDate: DateTime.utc(2027, 1, 15)),
        isNull,
      );
    });

    test('open bill includes partially paid bills', () {
      final partial = PaymentModel(
        id: 'p2',
        userId: 'u',
        cardId: 'hdfc',
        dueAmount: 5432.5,
        statementAmount: 15432.5,
        paidAmount: 10000,
        isPaid: true,
        dueDate: DateTime.utc(2026, 12, 15),
      );
      final open = BillMatcher.findOpenBill(payments: [partial], cardId: 'hdfc');
      expect(open?.id, 'p2');
      expect(BillMatcher.outstanding(open!), 5432.5);
    });

    test('fully paid bills are not open', () {
      final paid = PaymentModel(
        id: 'p3',
        userId: 'u',
        cardId: 'hdfc',
        dueAmount: 0,
        statementAmount: 100,
        paidAmount: 100,
        isPaid: true,
        dueDate: DateTime.utc(2026, 12, 15),
      );
      expect(BillMatcher.findOpenBill(payments: [paid], cardId: 'hdfc'), isNull);
    });
  });
}
