import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:card_nudge/presentation/screens/spend_analysis_screen.dart';
import 'package:card_nudge/presentation/providers/credit_card_provider.dart';
import 'package:card_nudge/presentation/providers/payment_provider.dart';
import 'package:card_nudge/presentation/providers/bank_provider.dart';
import 'package:card_nudge/presentation/providers/setting_provider.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/data/hive/models/settings_model.dart';
import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/presentation/widgets/spend_donut_chart_widget.dart';
import 'package:card_nudge/presentation/widgets/spend_card_breakdown_widget.dart';
import 'package:card_nudge/presentation/widgets/dashboard_compact_metric_tile.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../helpers/test_utilities.dart';
import '../../helpers/mock_providers.dart';

void main() {
  group('SpendAnalysisScreen Tests', () {
    late MockSettingsNotifier mockSettingsNotifier;

    setUp(() {
      mockSettingsNotifier =
          MockSettingsNotifier(SettingsModel(userId: 'user_1'));
    });

    testWidgets('renders properly with no data', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(
        const SpendAnalysisScreen(),
        overrides: [
          settingsProvider.overrideWith((ref) => mockSettingsNotifier),
          creditCardProvider.overrideWith(
            () => MockCreditCardNotifier(initialCards: []),
          ),
          paymentProvider.overrideWith(
            () => MockPaymentNotifier(initialPayments: []),
          ),
          bankProvider.overrideWith(() => MockBankNotifier()),
        ],
      ));

      await tester.pump();
      await tester.pump();

      expect(find.text('No Payment History'), findsOneWidget);
    });

    testWidgets('renders hero card, insight tiles, charts, and drill-down with data',
        (WidgetTester tester) async {
      final now = DateTime.now();
      final List<CreditCardModel> cards = [
        CreditCardModel(
          id: 'card_1',
          userId: 'user_1',
          name: 'Active Card',
          bankId: 'bank_1',
          last4Digits: '1234',
          billingDate: now,
          dueDate: now,
          cardType: CardType.Visa,
          creditLimit: 50000.0,
        ),
      ];

      final List<PaymentModel> payments = [
        PaymentModel(
          id: 'pay_1',
          userId: 'user_1',
          cardId: 'card_1',
          statementAmount: 25000.0,
          dueAmount: 0.0,
          minimumDueAmount: 5000.0,
          dueDate: now,
          isPaid: true,
          paidAmount: 25000.0,
          paymentDate: now,
        )
      ];

      await tester.pumpWidget(createTestApp(
        const SpendAnalysisScreen(),
        overrides: [
          settingsProvider.overrideWith((ref) => mockSettingsNotifier),
          creditCardProvider.overrideWith(
            () => MockCreditCardNotifier(initialCards: cards),
          ),
          paymentProvider.overrideWith(
            () => MockPaymentNotifier(initialPayments: payments),
          ),
          bankProvider.overrideWith(() => MockBankNotifier()),
        ],
      ));

      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify Hero card header
      expect(find.textContaining('ANNUAL SPEND'), findsOneWidget);
      expect(find.text('MONTHLY AVG'), findsOneWidget);
      expect(find.text('ACTIVE MONTHS'), findsOneWidget);
      expect(find.text('CARDS TRACKED'), findsOneWidget);

      // Verify 2x2 Insight Tiles
      expect(find.text('Peak Month'), findsOneWidget);
      expect(find.text('Lowest Month'), findsOneWidget);
      expect(find.text('Active Months'), findsOneWidget);
      expect(find.text('Spend Trend'), findsOneWidget);
      expect(find.byType(DashboardCompactMetricTile), findsNWidgets(4));

      // Verify Chart section and toggle
      expect(find.text('Monthly Spend Trend'), findsOneWidget);
      expect(find.byType(SegmentedButton<SpendChartMode>), findsOneWidget);
      expect(find.byType(BarChart), findsWidgets); // Trend chart + Drill-down chart

      // Verify Donut Chart widget and drilldown widget
      expect(find.byType(SpendDonutChartWidget), findsOneWidget);
      expect(find.byType(SpendCardBreakdownWidget), findsOneWidget);
      expect(find.text('Card Spend Distribution'), findsOneWidget);
      expect(find.text('Card Drill-down'), findsOneWidget);

      // Test chart mode toggle to Line
      await tester.tap(find.byIcon(Icons.show_chart_rounded).first);
      await tester.pump();
      expect(find.byType(LineChart), findsOneWidget);
    });
  });
}
