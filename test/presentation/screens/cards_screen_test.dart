import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:card_nudge/presentation/screens/cards_screen.dart';
import 'package:card_nudge/presentation/providers/user_provider.dart';
import 'package:card_nudge/presentation/providers/credit_card_provider.dart';
import 'package:card_nudge/data/hive/models/user_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/presentation/widgets/credit_card_color_dot_indicator.dart';
import 'package:card_nudge/presentation/widgets/empty_credit_card_list_widget.dart';
import 'package:card_nudge/presentation/widgets/credit_card_face.dart';
import 'package:card_nudge/presentation/providers/bank_provider.dart';
import 'package:card_nudge/presentation/providers/payment_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../helpers/test_utilities.dart';
import '../../helpers/mock_providers.dart';

void main() {
  group('CardsScreen Tests', () {
    late MockUserNotifier mockUserNotifier;
    late UserModel mockUser;

    setUp(() {
      mockUser = UserModel(id: 'user_1', email: 'test@example.com', firstName: 'John', lastName: 'Doe');
      mockUserNotifier = MockUserNotifier(mockUser);
    });

    testWidgets('renders loading state correctly', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        const CardsScreen(),
        overrides: [
          userProvider.overrideWith((ref) => mockUserNotifier),
          creditCardProvider.overrideWith(() => MockCreditCardNotifier(isLoading: true)),
          bankProvider.overrideWith(() => MockBankNotifier()),
          paymentProvider.overrideWith(() => MockPaymentNotifier()),
        ],
      ));

      await tester.pump();

      expect(find.byType(CreditCardColorDotIndicator), findsOneWidget);
    });

    testWidgets('renders empty state correctly', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        const CardsScreen(),
        overrides: [
          userProvider.overrideWith((ref) => mockUserNotifier),
          creditCardProvider.overrideWith(() => MockCreditCardNotifier(initialCards: [])),
          bankProvider.overrideWith(() => MockBankNotifier()),
          paymentProvider.overrideWith(() => MockPaymentNotifier()),
        ],
      ));

      await tester.pump();

      expect(find.byType(EmptyCreditCardListWidget), findsOneWidget);
    });

    testWidgets('renders list of active cards', (WidgetTester tester) async {
      final List<CreditCardModel> cards = [
        CreditCardModel(
          id: 'card_1',
          userId: 'user_1',
          name: 'Active Card',
          bankId: 'bank_1',
          last4Digits: '1234',
          billingDate: DateTime.now(),
          dueDate: DateTime.now(),
          cardType: CardType.Visa,
          creditLimit: 50000.0,
        ),
        CreditCardModel(
          id: 'card_2',
          userId: 'user_1',
          name: 'Archived Card',
          bankId: 'bank_1',
          last4Digits: '5678',
          billingDate: DateTime.now(),
          dueDate: DateTime.now(),
          cardType: CardType.MasterCard,
          creditLimit: 20000.0,
          isArchived: true,
        ),
      ];

      await tester.pumpWidget(createTestApp(
        const CardsScreen(),
        overrides: [
          userProvider.overrideWith((ref) => mockUserNotifier),
          creditCardProvider.overrideWith(() => MockCreditCardNotifier(initialCards: cards)),
          bankProvider.overrideWith(() => MockBankNotifier()),
          paymentProvider.overrideWith(() => MockPaymentNotifier()),
        ],
      ));

      await tester.pump();

      expect(find.byType(CreditCardFace), findsOneWidget);
      expect(find.text('All (1)'), findsOneWidget);
    });

    testWidgets('renders filter chips with smart visibility and filters cards correctly', (WidgetTester tester) async {
      final List<CreditCardModel> cards = [
        CreditCardModel(
          id: 'card_fav',
          userId: 'user_1',
          name: 'Fav Card',
          bankId: 'bank_1',
          last4Digits: '1111',
          billingDate: DateTime.now(),
          dueDate: DateTime.now(),
          cardType: CardType.Visa,
          creditLimit: 50000.0,
          isFavorite: true,
        ),
        CreditCardModel(
          id: 'card_auto',
          userId: 'user_1',
          name: 'Auto Card',
          bankId: 'bank_1',
          last4Digits: '2222',
          billingDate: DateTime.now(),
          dueDate: DateTime.now(),
          cardType: CardType.MasterCard,
          creditLimit: 50000.0,
          isAutoDebitEnabled: true,
        ),
      ];

      await tester.pumpWidget(createTestApp(
        const CardsScreen(),
        overrides: [
          userProvider.overrideWith((ref) => mockUserNotifier),
          creditCardProvider.overrideWith(() => MockCreditCardNotifier(initialCards: cards)),
          bankProvider.overrideWith(() => MockBankNotifier()),
          paymentProvider.overrideWith(() => MockPaymentNotifier()),
        ],
      ));

      await tester.pump();

      // All chip is always visible with count
      expect(find.text('All (2)'), findsOneWidget);

      // Smart visibility: Favorites (1) and Auto-Debit (1) should be visible because count > 0
      expect(find.text('Favorites (1)'), findsOneWidget);
      expect(find.text('Auto-Debit (1)'), findsOneWidget);

      // Overdue chip should be HIDDEN because overdue count is 0
      expect(find.textContaining('Overdue'), findsNothing);

      // Tap on Favorites chip to filter
      await tester.ensureVisible(find.text('Favorites (1)'));
      await tester.tap(find.text('Favorites (1)'));
      await tester.pump();

      // Only 1 card tile shown when filtered to Favorites
      expect(find.byType(CreditCardFace), findsOneWidget);
    });
  });
}
