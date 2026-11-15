// Guards against layouts overflowing on phones with large default font and
// display sizes (e.g. OnePlus). Fails with the overflow and its source line.
import 'dart:io';
import 'package:card_nudge/credit_card_app.dart' show maxTextScale;
import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/data/hive/models/settings_model.dart';
import 'package:card_nudge/data/hive/models/user_model.dart';
import 'package:card_nudge/l10n/app_localizations.dart';
import 'package:card_nudge/presentation/providers/bank_provider.dart';
import 'package:card_nudge/presentation/providers/credit_card_provider.dart';
import 'package:card_nudge/presentation/providers/payment_provider.dart';
import 'package:card_nudge/presentation/providers/setting_provider.dart';
import 'package:card_nudge/presentation/providers/user_provider.dart';
import 'package:card_nudge/presentation/screens/cards_screen.dart';
import 'package:card_nudge/presentation/screens/dashboard_screen.dart';
import 'package:card_nudge/presentation/screens/due_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../helpers/mock_providers.dart';

/// Real fonts, so widths match a device (the default test font draws every
/// glyph as a 1em square and over-reports overflows).
final _fontDir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';

Future<void> load(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(
      Future.value(ByteData.sublistView(File('$_fontDir/$f').readAsBytesSync())),
    );
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    if (Platform.environment['FLUTTER_ROOT'] == null) return;
    await load('Roboto', ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']);
    await load('MaterialIcons', ['materialicons-regular.otf']);
  });

  final now = DateTime.now();
  final banks = [
    BankModel(id: 'h', userId: '', name: 'HDFC Bank', code: 'HDFC', colorHex: 'FF0066B2', isDefault: true),
    BankModel(id: 's', userId: '', name: 'SBI Card', code: 'SBI', colorHex: 'FF1F5D36', isDefault: true),
    BankModel(id: 'i', userId: '', name: 'ICICI Bank', code: 'ICICI', colorHex: 'FFFF7E00', isDefault: true),
  ];
  CreditCardModel card(String id, String name, String bank, String l4, int bill, double limit, double used) => CreditCardModel(
    id: id, userId: 'u', name: name, bankId: bank, last4Digits: l4,
    billingDate: DateTime(now.year, now.month, now.day - bill),
    dueDate: DateTime(now.year, now.month, now.day - bill + 20),
    cardType: CardType.Visa, creditLimit: limit, currentUtilization: used, isFavorite: id == 'c1');
  final cards = [
    card('c1', 'Millennia Credit Card', 'h', '4321', 5, 250000, 112500),
    card('c2', 'SimplyClick', 's', '9876', 12, 100000, 8400),
    card('c3', 'Amazon Pay ICICI', 'i', '5544', 2, 300000, 64000),
  ];
  final payments = <PaymentModel>[
    for (final c in cards)
      for (var m = 5; m >= 1; m--)
        PaymentModel(userId: 'u', cardId: c.id, dueAmount: 0, statementAmount: 18000.0 + m * 3150, paidAmount: 18000.0 + m * 3150,
          isPaid: true, paymentDate: DateTime(now.year, now.month - m, 20), dueDate: DateTime(now.year, now.month - m, 22)),
    PaymentModel(userId: 'u', cardId: 'c1', dueAmount: 124567.5, statementAmount: 124567.5, minimumDueAmount: 6228, dueDate: DateTime(now.year, now.month, now.day + 3)),
    PaymentModel(userId: 'u', cardId: 'c3', dueAmount: 38250, statementAmount: 38250, minimumDueAmount: 1900, dueDate: DateTime(now.year, now.month, now.day - 1)),
  ];
  final user = UserModel(id: 'u', email: 'maanvik@example.com', firstName: 'Maanvik', lastName: 'Gupta');

  Widget app(Widget screen, double scale) => ProviderScope(
    overrides: [
      userProvider.overrideWith((ref) => MockUserNotifier(user)),
      settingsProvider.overrideWith((ref) => MockSettingsNotifier(SettingsModel(userId: 'u'))),
      creditCardProvider.overrideWith(() => MockCreditCardNotifier(initialCards: cards)),
      bankProvider.overrideWith(() => MockBankNotifier(initialBanks: banks)),
      paymentProvider.overrideWith(() => MockPaymentNotifier(initialPayments: payments)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue, fontFamily: 'Roboto'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: screen,
    ),
  );

  final screens = <String, Widget Function()>{
    'dashboard': () => const DashboardScreen(),
    'cards': () => const CardsScreen(),
    'dues': () => const DueScreen(),
  };
  final variants = <String, (double, double)>{
    // name: (logical width, text scale)
    'stock phone': (412, 1.0),
    // OnePlus defaults: larger display size (narrow logical width) and a
    // large font size, clamped by the app to maxTextScale.
    'OnePlus defaults': (360, maxTextScale),
  };

  for (final s in screens.entries) {
    for (final v in variants.entries) {
      testWidgets('${s.key} fits on ${v.key}', (t) async {
        final (width, scale) = v.value;
        t.view.devicePixelRatio = 3;
        t.view.physicalSize = Size(width * 3, 800 * 3);
        addTearDown(t.view.reset);
        final errors = <String>[];
        final prev = FlutterError.onError;
        FlutterError.onError = (d) {
          final msg = d.exceptionAsString().split('\n').first;
          final full = d.toString(minLevel: DiagnosticLevel.info);
          final where = RegExp(r'lib/[\w/]+\.dart:\d+').allMatches(full).map((m) => m.group(0)).toSet().join(' ');
          errors.add('$msg  $where');
        };
        await t.pumpWidget(app(s.value(), scale));
        await t.pump();
        await t.pump(const Duration(seconds: 2));
        FlutterError.onError = prev;
        expect(errors.toSet(), isEmpty, reason: 'layout overflowed');
      });
    }
  }
}
