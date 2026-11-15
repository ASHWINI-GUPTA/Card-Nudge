import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/data/hive/models/settings_model.dart';
import 'package:card_nudge/presentation/providers/credit_card_provider.dart';
import 'package:card_nudge/presentation/providers/setting_provider.dart';
import 'package:card_nudge/presentation/widgets/dashboard_month_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_utilities.dart';

void main() {
  final currentYear = DateTime.now().year;

  group('PaymentModel.isDelayed logic tests', () {
    test('returns false when payment is not paid', () {
      final payment = PaymentModel(
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 5000,
        statementAmount: 5000,
        dueDate: DateTime(currentYear, 10, 20),
        isPaid: false,
      );
      expect(payment.isDelayed, isFalse);
    });

    test('returns false when isNoPaymentRequired is true', () {
      final payment = PaymentModel(
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 0,
        statementAmount: 0,
        paidAmount: 0,
        dueDate: DateTime(currentYear, 10, 20),
        paymentDate: DateTime(currentYear, 10, 25),
        isPaid: true,
      );
      expect(payment.isNoPaymentRequired, isTrue);
      expect(payment.isDelayed, isFalse);
    });

    test('returns false when paid before due date', () {
      final payment = PaymentModel(
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 0,
        statementAmount: 5000,
        paidAmount: 5000,
        dueDate: DateTime(currentYear, 10, 20),
        paymentDate: DateTime(currentYear, 10, 18, 15, 30),
        isPaid: true,
      );
      expect(payment.isDelayed, isFalse);
    });

    test('returns false when paid ON due date (even with non-zero time / UTC)', () {
      final payment = PaymentModel(
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 0,
        statementAmount: 5000,
        paidAmount: 5000,
        dueDate: DateTime(currentYear, 10, 20, 0, 0, 0),
        paymentDate: DateTime.utc(currentYear, 10, 20, 14, 30),
        isPaid: true,
      );
      expect(payment.isDelayed, isFalse);
    });

    test('returns true when paid after due date calendar day', () {
      final payment = PaymentModel(
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 0,
        statementAmount: 5000,
        paidAmount: 5000,
        dueDate: DateTime(currentYear, 10, 20),
        paymentDate: DateTime(currentYear, 10, 21, 1, 0),
        isPaid: true,
      );
      expect(payment.isDelayed, isTrue);
    });
  });

  group('DashboardMonthWidget Widget Tests', () {
    final mockCard = CreditCardModel(
      id: 'c1',
      userId: 'u1',
      name: 'HDFC Regalia',
      bankId: 'b1',
      last4Digits: '4321',
      billingDate: DateTime(currentYear, 9, 25),
      dueDate: DateTime(currentYear, 10, 20),
      cardType: CardType.Visa,
      creditLimit: 100000,
    );

    testWidgets('renders month tiles and opens bottom sheet showing On Time badge', (
      WidgetTester tester,
    ) async {
      final onTimePayment = PaymentModel(
        id: 'p1',
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 0,
        statementAmount: 5000,
        paidAmount: 5000,
        dueDate: DateTime(currentYear, 10, 20),
        paymentDate: DateTime(currentYear, 10, 20, 16, 45), // Same day
        isPaid: true,
      );

      await tester.pumpWidget(
        createTestApp(
          Scaffold(
            body: SingleChildScrollView(
              child: DashboardMonthWidget(data: [onTimePayment]),
            ),
          ),
          overrides: [
            settingsProvider.overrideWith(
              (ref) => MockSettingsNotifier(SettingsModel(userId: 'u1')),
            ),
            creditCardProvider.overrideWith(
              () => MockCreditCardNotifier(initialCards: [mockCard]),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Oct tile should be present (contains 'Oct')
      final octFinder = find.textContaining('Oct');
      expect(octFinder, findsOneWidget);

      // Tap Oct to open bottom sheet
      await tester.tap(octFinder);
      await tester.pumpAndSettle();

      // Bottom sheet header and item should show "On Time"
      expect(find.text('On Time'), findsWidgets);
      // Card details should be shown
      expect(find.text('HDFC Regalia (•• 4321)'), findsOneWidget);
      // Subtitle should contain both Paid on and Due dates
      expect(find.textContaining('Paid on Oct 20'), findsOneWidget);
      expect(find.textContaining('Due Oct 20'), findsOneWidget);
    });

    testWidgets('shows Delayed badge when payment was made after due date', (
      WidgetTester tester,
    ) async {
      final delayedPayment = PaymentModel(
        id: 'p2',
        userId: 'u1',
        cardId: 'c1',
        dueAmount: 0,
        statementAmount: 5000,
        paidAmount: 5000,
        dueDate: DateTime(currentYear, 10, 20),
        paymentDate: DateTime(currentYear, 10, 24, 10, 0), // 4 days late
        isPaid: true,
      );

      await tester.pumpWidget(
        createTestApp(
          Scaffold(
            body: SingleChildScrollView(
              child: DashboardMonthWidget(data: [delayedPayment]),
            ),
          ),
          overrides: [
            settingsProvider.overrideWith(
              (ref) => MockSettingsNotifier(SettingsModel(userId: 'u1')),
            ),
            creditCardProvider.overrideWith(
              () => MockCreditCardNotifier(initialCards: [mockCard]),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Tap Oct tile
      final octFinder = find.textContaining('Oct');
      expect(octFinder, findsOneWidget);
      await tester.tap(octFinder);
      await tester.pumpAndSettle();

      // Should show Delayed badge in header and on payment item
      expect(find.text('Delayed'), findsWidgets);
      expect(find.textContaining('Paid on Oct 24'), findsOneWidget);
      expect(find.textContaining('Due Oct 20'), findsOneWidget);
    });
  });
}
