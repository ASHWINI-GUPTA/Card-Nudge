import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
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

    test('unknown last 4 falls back to bank, then asks', () {
      final m = BillMatcher.matchCard(reading: reading(last4: '0000'), cards: cards, banks: banks);
      expect(m.cardId, isNull);
      expect(m.reason, contains('0000'));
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
