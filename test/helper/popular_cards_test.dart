import 'package:card_nudge/constants/popular_cards.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds a saved card whatever its casing or suffix', () {
    expect(findPopularCard('SBI Card', 'PRIME')?.name, 'Prime');
    expect(findPopularCard('HDFC Bank', 'Millennia Credit Card'), isNotNull);
    expect(findPopularCard('HDFC Bank', 'Coral'), isNull);
    expect(findPopularCard(null, 'Coral'), isNull);
  });

  test('suggests by chosen bank, or by name across banks', () {
    expect(
      suggestPopularCards('ICICI Bank', '').every((c) => c.bank == 'icici'),
      isTrue,
    );
    expect(suggestPopularCards(null, 'flip').single.bank, 'axis');
    expect(suggestPopularCards(null, ''), isEmpty);
  });
}
