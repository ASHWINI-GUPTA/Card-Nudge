import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/detected_message_model.dart';
import 'package:card_nudge/data/hive/models/settings_model.dart';
import 'package:card_nudge/presentation/providers/bill_detection_provider.dart';
import 'package:card_nudge/presentation/providers/credit_card_provider.dart';
import 'package:card_nudge/presentation/providers/setting_provider.dart';
import 'package:card_nudge/presentation/screens/detected_bills_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_utilities.dart';

final _card = CreditCardModel(
  id: 'rbl',
  userId: 'u',
  name: 'Platinum',
  bankId: 'b',
  last4Digits: '2211',
  billingDate: DateTime.utc(2026, 12, 1),
  dueDate: DateTime.utc(2026, 12, 21),
  cardType: CardType.Visa,
  creditLimit: 100000,
);

DetectedMessageModel _message(
  String id,
  String body, {
  double? total,
  DateTime? due,
  String status = DetectionStatus.review,
}) => DetectedMessageModel(
  id: id,
  packageName: 'com.google.android.apps.messaging',
  sender: 'AD-RBLBNK',
  body: body,
  receivedAt: DateTime.utc(2026, 12, 10),
  intent: 'statement',
  bankKey: 'rbl',
  cardId: 'rbl',
  totalAmount: total,
  dueDate: due,
  status: status,
);

Future<void> _pump(
  WidgetTester tester,
  List<DetectedMessageModel> messages, {
  bool access = true,
}) async {
  const channel = MethodChannel('in.fnlsg.card/notification_listener');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    channel,
    (call) async => call.method == 'isPermissionGranted' ? access : null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    ),
  );
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    createTestApp(
      const DetectedBillsScreen(),
      overrides: [
        settingsProvider.overrideWith(
          (ref) => MockSettingsNotifier(SettingsModel(userId: 'u')),
        ),
        creditCardProvider.overrideWith(
          () => MockCreditCardNotifier(initialCards: [_card]),
        ),
        detectedMessagesProvider.overrideWith((ref) => Stream.value(messages)),
      ],
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('groups messages by what the user needs to do', (tester) async {
    await _pump(tester, [
      _message('a', 'ready', total: 12450, due: DateTime.utc(2026, 12, 28)),
      _message('b', 'needs date', total: 4999),
      _message('c', 'Your card statement is ready.'),
      _message('d', 'spent', status: DetectionStatus.skipped),
    ]);

    expect(find.text('Ready to add · 1'), findsOneWidget);
    expect(find.text('Check these · 2'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Skipped messages (1)'), 200);
    expect(find.text("Couldn't read"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing due date is filled with one tap', (tester) async {
    await _pump(tester, [
      _message(
        'b',
        'Total outstanding on your RBL Credit Card ending 2211 is Rs 4,999. '
            'Min Rs 250. Statement dated 01-12-2026. Clear it within 18 days.',
        total: 4999,
      ),
    ]);
    await tester.tap(find.text('Complete'));
    await tester.pumpAndSettle();

    FilledButton add() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add to dues'),
    );
    expect(add().onPressed, isNull);
    final chip = find.textContaining('(18 days)');
    await tester.dragUntilVisible(
      chip,
      find.byType(ListView).last,
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(add().onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unreadable bill can be typed in', (tester) async {
    await _pump(tester, [_message('c', 'Your card statement is ready.')]);
    await tester.tap(find.text('Fill in'));
    await tester.pumpAndSettle();

    expect(find.text('Fill in this bill'), findsOneWidget);
    // Total and minimum due, both typed because the message has no amounts.
    expect(find.byType(TextFormField), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).first, '1,500');
    final usual = find.textContaining("Card's usual");
    await tester.dragUntilVisible(
      usual,
      find.byType(ListView).last,
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(usual);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Add to dues'),
          )
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('says what is wrong when access is off', (tester) async {
    await _pump(tester, [], access: false);
    expect(find.text('Not receiving messages'), findsOneWidget);
    expect(find.text('Allow'), findsOneWidget);
    expect(find.text('Missed one?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pasted text is previewed and an OTP is refused', (tester) async {
    await _pump(tester, []);
    await tester.tap(find.text('Paste SMS'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Your OneCard bill of Rs 3,400 is due on 18 Dec.',
    );
    await tester.pump();
    expect(find.textContaining('3,400'), findsWidgets);

    await tester.enterText(find.byType(TextField), '482913 is your OTP');
    await tester.pump();
    expect(find.text('This looks like an OTP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
