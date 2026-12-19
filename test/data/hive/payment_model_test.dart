import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PaymentModel payment(DateTime dueDate) => PaymentModel(
    userId: 'u',
    cardId: 'c',
    dueAmount: 100,
    dueDate: dueDate,
  );

  test('a UTC due date is read as the local calendar day', () {
    final local = DateTime(2026, 12, 15);
    final model = payment(local.toUtc());

    expect(model.dueDate.isUtc, isFalse);
    expect(model.dueDate, local);
    expect(model.copyWith(dueDate: local.toUtc()).dueDate, local);
  });

  test('a local due date is unchanged', () {
    final local = DateTime(2026, 12, 15);

    expect(payment(local).dueDate, local);
  });
}
