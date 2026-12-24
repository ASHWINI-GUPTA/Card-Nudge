import 'package:flutter/painting.dart';

import '../data/enums/card_type.dart';

/// A well-known card: what to suggest while typing, and how to tint its face.
///
/// Colours are approximations of the real card's look (not bank artwork), and
/// all are dark enough for the white text on the face. Networks are the common
/// variant; the user can change it.
class PopularCard {
  const PopularCard(
    this.bank,
    this.name,
    this.network,
    this.color, {
    this.silverChip = false,
    this.flat = false,
  });

  /// Most cards have a gold chip; some carry a silver one.
  final bool silverChip;

  /// A solid face (matte black and the like) rather than a gradient.
  final bool flat;

  /// Lower-case fragment of the bank's name, e.g. "hdfc".
  final String bank;
  final String name;
  final CardType network;
  final Color color;
}

const _v = CardType.Visa;
const _m = CardType.MasterCard;
const _r = CardType.RuPay;
const _a = CardType.AMEX;
const _d = CardType.DinersClub;

const popularCards = <PopularCard>[
  PopularCard('hdfc', 'Millennia', _v, Color(0xFF1B2A6B)),
  PopularCard('hdfc', 'MoneyBack+', _v, Color(0xFF1F4E8C)),
  PopularCard('hdfc', 'Regalia Gold', _v, Color(0xFF8A6A24)),
  PopularCard(
    'hdfc',
    'Infinia',
    _v,
    Color(0xFF1C1C22),
    silverChip: true,
    flat: true,
  ),
  PopularCard(
    'hdfc',
    'Diners Club Black',
    _d,
    Color(0xFF111114),
    silverChip: true,
    flat: true,
  ),
  PopularCard('hdfc', 'Swiggy', _m, Color(0xFFC25410)),
  PopularCard('hdfc', 'Tata Neu Infinity', _r, Color(0xFF3B1E6E)),
  PopularCard('hdfc', 'Privilege', _v, Color(0xFF4A2F5E)),
  PopularCard(
    'icici',
    'Amazon Pay',
    _v,
    Color(0xFF0B0B0D),
    silverChip: true,
    flat: true,
  ),
  PopularCard('icici', 'Coral', _v, Color(0xFFB4453A)),
  PopularCard('icici', 'Rubyx', _v, Color(0xFF8E1B3A)),
  PopularCard('icici', 'Sapphiro', _v, Color(0xFF12356B)),
  PopularCard('icici', 'Emeralde', _v, Color(0xFF0E4B3B)),
  PopularCard('icici', 'Platinum', _v, Color(0xFF5A6270)),
  PopularCard('sbi', 'Cashback', _v, Color(0xFF0B5D7A)),
  PopularCard('sbi', 'SimplyCLICK', _v, Color(0xFF1C6E8C)),
  PopularCard('sbi', 'SimplySAVE', _v, Color(0xFF2B5C9A)),
  PopularCard('sbi', 'Prime', _v, Color(0xFF4B3A78)),
  PopularCard('sbi', 'Elite', _v, Color(0xFF1D1D26)),
  PopularCard('sbi', 'BPCL Octane', _v, Color(0xFF14406B)),
  PopularCard('axis', 'Flipkart', _m, Color(0xFF1F3F99)),
  PopularCard('axis', 'ACE', _v, Color(0xFF2E2E38)),
  PopularCard('axis', 'My Zone', _v, Color(0xFF6B1F5C)),
  PopularCard('axis', 'Neo', _m, Color(0xFF7A1F4B)),
  PopularCard('axis', 'Atlas', _v, Color(0xFF173A4A)),
  PopularCard(
    'axis',
    'Magnus',
    _m,
    Color(0xFF151515),
    silverChip: true,
    flat: true,
  ),
  PopularCard('axis', 'Airtel', _m, Color(0xFF9E1B1F)),
  PopularCard('rbl', 'Shoprite', _m, Color(0xFF7A2233)),
  PopularCard('rbl', 'Binge', _m, Color(0xFF3A2A7A)),
  PopularCard('kotak', '811', _v, Color(0xFFA5222C)),
  PopularCard('kotak', 'League Platinum', _v, Color(0xFF343B46)),
  PopularCard('idfc', 'FIRST Millennia', _v, Color(0xFF7D1F33)),
  PopularCard('idfc', 'FIRST Wealth', _v, Color(0xFF1E1A1C)),
  PopularCard('indusind', 'Legend', _v, Color(0xFF2A2320)),
  PopularCard('indusind', 'Tiger', _v, Color(0xFF8A4B12)),
  PopularCard('hsbc', 'Live+', _v, Color(0xFF8F1018)),
  PopularCard('hsbc', 'Platinum', _v, Color(0xFF50545C)),
  PopularCard('au', 'LIT', _v, Color(0xFF4C1D7A)),
  PopularCard('punjab', 'RuPay Platinum', _r, Color(0xFF7C1238)),
  PopularCard('american express', 'Platinum Travel', _a, Color(0xFF59616E)),
  PopularCard('american express', 'Membership Rewards', _a, Color(0xFF7A6231)),
];

/// Lower case, without "credit card" or punctuation other than "+".
String _key(String s) => s
    .toLowerCase()
    .replaceAll('credit card', '')
    .replaceAll(RegExp(r'[^a-z0-9+]'), '');

bool _isBank(PopularCard c, String bankName) =>
    RegExp('\\b${c.bank}', caseSensitive: false).hasMatch(bankName);

/// The known card with exactly this name at this bank, if any.
PopularCard? findPopularCard(String? bankName, String cardName) {
  if (bankName == null) return null;
  final name = _key(cardName);
  for (final c in popularCards) {
    if (_isBank(c, bankName) && _key(c.name) == name) return c;
  }
  return null;
}

/// Cards whose name contains [query], limited to [bankName] when one is chosen.
/// With no bank and no query there is nothing useful to suggest.
Iterable<PopularCard> suggestPopularCards(String? bankName, String query) {
  final q = _key(query);
  if (bankName == null && q.isEmpty) return const [];
  return popularCards.where(
    (c) =>
        (bankName == null || _isBank(c, bankName)) && _key(c.name).contains(q),
  );
}
