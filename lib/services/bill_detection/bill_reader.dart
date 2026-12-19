/// Reader for Indian credit-card SMS / bank-app notifications.
///
/// Pure Dart (no Flutter / Hive imports) so it can be unit tested against a
/// corpus of real-world messages. It does not depend on templates:
///
///  1. **Keyword gate.** A message about a card (or from a known bank) with a
///     bill or money word is kept. Anything else, and real OTPs, are ignored.
///  2. **Skip rules.** Spends, offers, refunds and failed payments are kept
///     aside (the user can recover them).
///  3. **Best-effort read.** Every other message goes to review. Amount,
///     minimum, date and card are read independently; whatever is missing the
///     user fills in from the other values found in the message.
library;

enum BillIntent { statement, reminder, payment, ignore }

/// Why a message that passed the keyword gate is not offered as a bill.
enum SkipReason {
  spend('Spend'),
  offer('Offer'),
  refund('Refund'),
  failed('Failed payment'),
  other('Not a bill');

  final String label;
  const SkipReason(this.label);
}

/// A value found in the message together with its character range, so the UI
/// can highlight it.
class FieldMatch {
  final double? amount;
  final DateTime? date;
  final String? last4;
  final int start;
  final int end;

  const FieldMatch({
    this.amount,
    this.date,
    this.last4,
    required this.start,
    required this.end,
  });
}

/// One amount found in a message, with what the words before it say it is.
class AmountOption {
  final FieldMatch match;
  final bool isTotal;
  final bool isMin;

  /// A limit, balance, reward or fee: never pre-filled.
  final bool isOther;

  const AmountOption(
    this.match, {
    this.isTotal = false,
    this.isMin = false,
    this.isOther = false,
  });

  double get value => match.amount!;
}

/// One date found in a message.
class DateOption {
  final FieldMatch match;
  final bool isDue;

  /// The date the statement was made, which is not the due date.
  final bool isStatementDate;

  /// Set for "within 18 days" style wording.
  final int? relativeDays;

  const DateOption(
    this.match, {
    this.isDue = false,
    this.isStatementDate = false,
    this.relativeDays,
  });

  DateTime get date => match.date!;
}

class BillReading {
  final BillIntent intent;

  /// Non-null when the message is kept aside instead of offered for review.
  final SkipReason? skip;
  final String? bankKey;
  final FieldMatch? total;
  final FieldMatch? min;

  /// Due date for bills; the date it was paid for payments.
  final FieldMatch? dueDate;
  final FieldMatch? card;

  /// The value was picked from several candidates and should be checked.
  final bool totalUnsure;
  final bool dateUnsure;

  const BillReading({
    required this.intent,
    this.skip,
    this.bankKey,
    this.total,
    this.min,
    this.dueDate,
    this.card,
    this.totalUnsure = false,
    this.dateUnsure = false,
  });
}

class BillReader {
  BillReader._();

  // ---------------------------------------------------------------- Banks

  /// Bank key -> fragments found in DLT sender IDs (e.g. "VM-HDFCBK") or body.
  static const Map<String, List<String>> bankAliases = {
    'idfc': ['idfcfb', 'idfc'],
    'hdfc': ['hdfcbk', 'hdfc'],
    'icici': ['icicib', 'icici'],
    'axis': ['axisbk', 'axis'],
    'kotak': ['kotakb', 'kotak'],
    'sbi': [
      'sbicrd',
      'sbicard',
      'sbiinb',
      'sbi card',
      'state bank of india',
      'sbi',
    ],
    'au': ['aubank', 'au small finance', 'au bank'],
    'yes': ['yesbnk', 'yes bank'],
    'indusind': ['indusb', 'indusind'],
    'rbl': ['rblbnk', 'rbl'],
    'hsbc': ['hsbcin', 'hsbc'],
    'sc': ['scbank', 'standard chartered'],
    'amex': ['amexin', 'american express', 'amex'],
    'bob': ['bobcrd', 'bobcard', 'bob card', 'bank of baroda'],
    'federal': ['fedbnk', 'federal bank'],
    'onecard': ['onecrd', 'onecard'],
    'pnb': ['pnbcrd', 'pnbsms', 'pnbbnk', 'punjab national', 'pnb'],
    'canara': ['canbnk', 'canara'],
    'union': ['unionb', 'union bank'],
    'idbi': ['idbibk', 'idbi'],
  };

  /// Words a bank's name in the app may contain, per bank key. Used to match
  /// a detected bank to the user's cards.
  static const Map<String, List<String>> bankNameHints = {
    'idfc': ['idfc'],
    'hdfc': ['hdfc'],
    'icici': ['icici'],
    'axis': ['axis'],
    'kotak': ['kotak'],
    'sbi': ['sbi', 'state bank'],
    'au': ['au small', 'au bank', 'au '],
    'yes': ['yes bank'],
    'indusind': ['indusind'],
    'rbl': ['rbl'],
    'hsbc': ['hsbc'],
    'sc': ['standard chartered', 'stanchart'],
    'amex': ['american express', 'amex'],
    'bob': ['baroda', 'bob'],
    'federal': ['federal'],
    'onecard': ['onecard', 'one card'],
    'pnb': ['pnb', 'punjab national'],
    'canara': ['canara'],
    'union': ['union bank'],
    'idbi': ['idbi'],
  };

  static const Map<String, String> bankDisplayNames = {
    'idfc': 'IDFC FIRST Bank',
    'hdfc': 'HDFC Bank',
    'icici': 'ICICI Bank',
    'axis': 'Axis Bank',
    'kotak': 'Kotak Bank',
    'sbi': 'SBI Card',
    'au': 'AU Bank',
    'yes': 'YES Bank',
    'indusind': 'IndusInd Bank',
    'rbl': 'RBL Bank',
    'hsbc': 'HSBC',
    'sc': 'Standard Chartered',
    'amex': 'American Express',
    'bob': 'BOB Card',
    'federal': 'Federal Bank',
    'onecard': 'OneCard',
    'pnb': 'PNB',
    'canara': 'Canara Bank',
    'union': 'Union Bank',
    'idbi': 'IDBI Bank',
  };

  static String? bankKeyOf(String sender, String body) {
    final s = sender.toLowerCase();
    for (final e in bankAliases.entries) {
      if (e.value.any(s.contains)) return e.key;
    }
    final b = body.toLowerCase();
    for (final e in bankAliases.entries) {
      for (final alias in e.value) {
        if (RegExp(r'\b' + RegExp.escape(alias) + r'\b').hasMatch(b)) {
          return e.key;
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- Gate

  static RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

  static final _otp = _re(r'\botp\b|one[- ]time password|verification code');

  /// "Never share OTP with anyone": a warning, not an OTP message.
  static final _otpWarning = _re(
    r"\b(?:never|do not|don'?t)\s+(?:share|disclose|reveal)\b[^.!\n]*|"
    r'\b(?:never|not)\s+(?:asks?|calls?)\b[^.!\n]*',
  );

  /// True for a message that carries a one-time password. These are never
  /// stored.
  static bool isOtp(String text) =>
      _otp.hasMatch(text.replaceAll(_otpWarning, ' '));

  static final _cardWord = _re(r'card|\bcc\b');
  static final _billWord = _re(
    r'\bdues?\b|statement|\bbill\b|outstanding|payable|pay by|last date|'
    r'\btad\b|\bmad\b|auto ?pay|(?:min|minimum|total) (?:amt|amount)',
  );
  static final _moneyWord = _re(
    r'payment|\bpaid\b|received|credited|spent|debited|\btxn\b|transaction|'
    r'purchase|refund|revers|cashback|offer|pre-?approved|\bemi\b|upgrade',
  );

  /// Bank products that are not credit cards, when no card is mentioned.
  static final _notCardProduct = _re(r'\bloan\b|savings|salary|fixed deposit');

  static bool _passesGate(String sender, String body, String? bankKey) {
    final hasCard = _cardWord.hasMatch(body) || _cardWord.hasMatch(sender);
    final hasBill = _billWord.hasMatch(body);
    if (hasCard) return hasBill || _moneyWord.hasMatch(body);
    // Without "card", only a known bank talking about a bill qualifies, so
    // ordinary account transactions are never stored.
    return bankKey != null && hasBill && !_notCardProduct.hasMatch(body);
  }

  // ---------------------------------------------------------------- Intent

  /// Wording that only a bill uses. It outweighs offer / cashback footers.
  static final _hardBill = _re(
    r'\bstatement\b|bill (?:is )?(?:generated|ready)|'
    r'(?:total|min(?:imum)?)(?: amt\.?| amount)? due|due date|due (?:on|by)|'
    r'\bis due\b|pay(?:able)? by|last date|\btad\b|\bmad\b|'
    r'outstanding (?:of|on)',
  );
  static final _failed = _re(
    r'(?:payment|transaction|txn|auto ?pay).{0,60}(?:failed|declined|unsuccessful|bounced)|'
    r'(?:failed|declined) .{0,30}(?:payment|transaction|txn)',
  );
  static final _spend = _re(
    r'\bspent\b|\b(?:txn|transaction|purchase) of\b|'
    r'(?:rs\.?|inr|₹)\s*[0-9][0-9,.]* (?:was |has been |is )?(?:debited|withdrawn)(?!.{0,40}towards)|'
    r'\b(?:debited|txn|transaction)\b.{0,60}\bat\b|'
    r'\bpaid\b.{0,40}\b(?:using|via|with|from)\b.{0,30}\bcard\b',
  );
  static final _offer = _re(
    r'offer|pre-?approved|upgrade|apply now|convert .{0,40}\bemi\b|'
    r'\bget\b.{0,25}(?:cashback|reward|\boff\b)|[0-9]+% (?:off|cashback)',
  );
  static final _refund = _re(r'refund|revers(?:al|ed)|charge ?back|cashback');
  static final _paymentWord = _re(r'\bpayment\b|\bpaid\b');
  static final _payment = _re(
    r'(?:payment|amount) of .{0,40}(?:received|credited)|received (?:your )?payment|'
    r'thank you for (?:your|the) payment|payment .{0,70}(?:successful|was received)|'
    // "Rs 5,000 paid to HDFC Credit Card XX1234" (UPI apps).
    r'\bpaid\b.{0,30}\bto\b(?:(?!using|via|with|from).){0,30}(?:credit ?card|card bill|card (?:ending|no|xx|\*|•))|'
    r'credited to (?:your )?.{0,40}card|'
    r'payment .{0,60}(?:processed|posted|received)|'
    r'(?:received|recd\.?) (?:(?:rs\.?|inr|₹)\s*[0-9][0-9,.]* )?(?:towards|on|for|against) (?:your )?.{0,40}card',
  );

  /// Clauses that mention a payment which has not happened.
  static final _notYetPaid = _re(
    r'\bif\b[^.!\n]{0,40}\b(?:paid|payment)\b[^.!\n]*|ignore if paid|'
    r'will be (?:processed|posted|received|debited|credited|paid)',
  );

  static ({BillIntent intent, SkipReason? skip}) _classify(String body) {
    final text = body.replaceAll(_otpWarning, ' ').replaceAll(_notYetPaid, ' ');
    final billIntent =
        _re(r'statement|bill (?:is )?(?:generated|ready)').hasMatch(text)
            ? BillIntent.statement
            : BillIntent.reminder;
    ({BillIntent intent, SkipReason? skip}) skipped(SkipReason r) => (
      intent: billIntent,
      skip: r,
    );

    final hardBill = _hardBill.hasMatch(text);
    if (_failed.hasMatch(text) && !hardBill) return skipped(SkipReason.failed);
    if (_spend.hasMatch(text) && !hardBill) return skipped(SkipReason.spend);
    if (!hardBill && !_paymentWord.hasMatch(text)) {
      if (_offer.hasMatch(text)) return skipped(SkipReason.offer);
      if (_refund.hasMatch(text)) return skipped(SkipReason.refund);
    }
    // A statement can say "payments received after the due date…".
    final statementWithDues =
        billIntent == BillIntent.statement &&
        _re(r'(?:total|min(?:imum)?)(?: amt\.?| amount)? due').hasMatch(text);
    if (_payment.hasMatch(text) && !statementWithDues) {
      return (intent: BillIntent.payment, skip: null);
    }
    if (!hardBill && _offer.hasMatch(text)) return skipped(SkipReason.offer);
    if (_billWord.hasMatch(text)) return (intent: billIntent, skip: null);
    return skipped(SkipReason.other);
  }

  // ---------------------------------------------------------------- Dates

  static const _months = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];
  static const _month =
      r'(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
      r'aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)(?![a-z])';

  static final _numericDate = _re(
    r'\b([0-9]{1,2})[-/.]([0-9]{1,2})[-/.]([0-9]{4}|[0-9]{2})\b',
  );
  static final _isoDate = _re(r'\b(20[0-9]{2})-([0-9]{1,2})-([0-9]{1,2})\b');
  static final _dayMonth = _re(
    r'\b([0-9]{1,2})(?:st|nd|rd|th)?[-\s]?' +
        _month +
        r"\.?(?:[-,\s']+(20[0-9]{2}|[0-9]{2}(?![0-9]|[:,.][0-9])))?",
  );
  static final _monthDay = _re(
    r'\b' +
        _month +
        r'\.?[-\s]?([0-9]{1,2})(?:st|nd|rd|th)?(?![0-9:])'
            r"(?:[,\s']+(20[0-9]{2}))?",
  );
  static final _inDays = _re(r'\b(?:within|in)\s+([0-9]{1,2})\s+days?\b');

  static final _dueCue = _re(r'\bdue\b|\bby\b|\bpay|before|last date|\btill\b');
  static final _statementCue = _re(
    r'dated|statement date|generated|statement (?:on|of)|\bas (?:on|of)\b|period|\bfrom\b',
  );

  /// Every date in [t], in reading order. [now] anchors dates without a year
  /// and "within N days"; pass the time the message arrived.
  static List<DateOption> dates(String t, DateTime now) {
    final found = <({DateTime date, int start, int end, int? days})>[];
    void add(int y, int mo, int d, int start, int end) {
      if (found.any((f) => start < f.end && end > f.start)) return;
      final date = DateTime.utc(y, mo, d);
      // DateTime rolls invalid dates over (31 Feb -> 3 Mar).
      if (date.month != mo || date.day != d) return;
      found.add((date: date, start: start, end: end, days: null));
    }

    int year(String? raw, int d, int mo) {
      if (raw == null) return _inferYear(d, mo, now);
      final y = int.parse(raw);
      return y < 100 ? y + 2000 : y;
    }

    for (final m in _isoDate.allMatches(t)) {
      add(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), m.start, m.end);
    }
    for (final m in _numericDate.allMatches(t)) {
      final d = int.parse(m[1]!);
      final mo = int.parse(m[2]!);
      add(year(m[3], d, mo), mo, d, m.start, m.end);
    }
    for (final m in _dayMonth.allMatches(t)) {
      final d = int.parse(m[1]!);
      final mo = _months.indexOf(m[2]!.substring(0, 3).toLowerCase()) + 1;
      add(year(m[3], d, mo), mo, d, m.start, m.end);
    }
    for (final m in _monthDay.allMatches(t)) {
      final mo = _months.indexOf(m[1]!.substring(0, 3).toLowerCase()) + 1;
      final d = int.parse(m[2]!);
      add(year(m[3], d, mo), mo, d, m.start, m.end);
    }
    for (final m in _inDays.allMatches(t)) {
      final days = int.parse(m[1]!);
      found.add((
        date: DateTime.utc(now.year, now.month, now.day + days),
        start: m.start,
        end: m.end,
        days: days,
      ));
    }
    found.sort((a, b) => a.start.compareTo(b.start));

    var previousEnd = 0;
    return [
      for (final f in found)
        () {
          final from = _clamp(f.start - 28, previousEnd, f.start);
          final before = t.substring(from, f.start);
          previousEnd = f.end;
          final due = _lastIndex(_dueCue, before);
          final statement = _lastIndex(_statementCue, before);
          return DateOption(
            FieldMatch(date: f.date, start: f.start, end: f.end),
            isDue: due > statement,
            isStatementDate: statement > due,
            relativeDays: f.days,
          );
        }(),
    ];
  }

  /// A date without a year is assumed to be the next occurrence (allowing
  /// for dates up to 30 days in the past, e.g. a late reminder).
  static int _inferYear(int day, int month, DateTime now) {
    var y = now.year;
    final candidate = DateTime.utc(y, month, day);
    if (candidate.isBefore(now.subtract(const Duration(days: 30)))) y++;
    return y;
  }

  // ---------------------------------------------------------------- Card

  /// Masked last 4 digits: "XX1234", "x1234", "*4455", "••1234",
  /// "ending 1234", "ending with - 1234".
  static final _cardMasked = _re(
    r'(?:\bx+|\*+|•+|\.{2,}|ending(?:\s+(?:with|in))?)\s*[-:]?\s*([0-9]{4})\b',
  );

  /// Unmasked digits after "card": "Card Statement for 1818", "Card no. 1234".
  static final _cardNamed = _re(
    r'\bcard\b[^0-9\n]{0,30}?\b(?:for|no\.?|number|num)\s*:?\s*([0-9]{4})\b(?![-/.][0-9])',
  );

  /// Only 2–3 digits after a mask: "ending XX65", "**123".
  static final _cardShort = _re(r'(?:\bxx+|\*{2,}|•{2,})\s*([0-9]{2,3})\b');

  /// The card's trailing digits (usually 4, sometimes only 2–3).
  static FieldMatch? findCard(String t) {
    for (final re in [_cardMasked, _cardNamed, _cardShort]) {
      final m = re.firstMatch(t);
      if (m == null) continue;
      final digits = m.group(1)!;
      final start = m.start + m.group(0)!.lastIndexOf(digits);
      return FieldMatch(
        last4: digits,
        start: start,
        end: start + digits.length,
      );
    }
    return null;
  }

  // ---------------------------------------------------------------- Amounts

  static final _currencyAmount = _re(
    r'(?:₹|\bINR|\bRs\.?|\bRe\.)\s*[:\-]?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
  );

  /// "3,250.00" or "162.50" written without a currency.
  static final _plainAmount = _re(
    r'(?<![\w/.,\-])([0-9]{1,3}(?:,[0-9]{2,3})+(?:\.[0-9]{1,2})?|[0-9]+\.[0-9]{2})(?![\w/\-])',
  );

  /// "Total due 2446": a whole number right after a bill label.
  static final _labelledNumber = _re(
    r'(?:amount due|amt due|total due|outstanding|\btad\b|\bmad\b|'
    r'min(?:imum)?(?: amt| amount)?(?: due)?)\s*(?:is|of|:|=|-)?\s*'
    r'([0-9]+)(?![\w/,]|[-.][0-9a-z])',
  );

  static final _minCue = _re(r'\bmin|\bmad\b');
  static final _totalCue = _re(
    r'total|\btad\b|amt due|amount due|payable|outstanding|payment of|bill of|'
    r'bill amount|amount\s*:|due of|dues? (?:is|of)',
  );
  static final _otherCue = _re(
    r'limit|\bavl|available|balance|\bbal\b|cashback|reward|earned|saved|\bfee|charge',
  );

  static double? parseAmount(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[^0-9.,]'), '')
        .replaceAll(RegExp(r'^[.,]+|[.,]+$'), '')
        .replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  /// Every amount in [t], in reading order.
  static List<AmountOption> amounts(String t) {
    final taken = <(int, int)>[
      for (final d in dates(t, DateTime.utc(2000)))
        (d.match.start, d.match.end),
    ];
    final card = findCard(t);
    if (card != null) taken.add((card.start, card.end));

    final found = <({double value, int start, int end, int labelEnd})>[];
    for (final re in [_currencyAmount, _plainAmount, _labelledNumber]) {
      for (final m in re.allMatches(t)) {
        final raw = m.group(1)!;
        final start = m.start + m.group(0)!.lastIndexOf(raw);
        final end = start + raw.length;
        final value = parseAmount(raw);
        if (value == null) continue;
        if (taken.any((r) => start < r.$2 && end > r.$1)) continue;
        taken.add((start, end));
        // For a labelled number the label is part of the match itself.
        found.add((
          value: value,
          start: start,
          end: end,
          labelEnd: re == _currencyAmount ? m.start : start,
        ));
      }
    }
    found.sort((a, b) => a.start.compareTo(b.start));

    var previousEnd = 0;
    return [
      for (final f in found)
        () {
          final from = _clamp(f.labelEnd - 30, previousEnd, f.labelEnd);
          final before = t.substring(from, f.labelEnd);
          previousEnd = f.end;
          final min = _lastIndex(_minCue, before);
          final total = _lastIndex(_totalCue, before);
          final other = _lastIndex(_otherCue, before);
          // "Min Due of Rs 123" also reads like a total ("due of"), so a
          // nearby "min" wins unless "total" comes after it.
          final isMin =
              min >= 0 &&
              before.length - min <= 24 &&
              !_re(
                r'total|tad|outstanding|limit',
              ).hasMatch(before.substring(min));
          final isOther = !isMin && other > total;
          return AmountOption(
            FieldMatch(amount: f.value, start: f.start, end: f.end),
            isMin: isMin,
            isOther: isOther,
            isTotal: !isMin && !isOther && total >= 0,
          );
        }(),
    ];
  }

  // ---------------------------------------------------------------- Read

  static BillReading read({
    required String sender,
    required String body,
    DateTime? now,
  }) {
    final bankKey = bankKeyOf(sender, body);
    if (isOtp(body) || !_passesGate(sender, body, bankKey)) {
      return BillReading(intent: BillIntent.ignore, bankKey: bankKey);
    }
    final c = _classify(body);
    return extract(
      sender: sender,
      body: body,
      intent: c.intent,
      skip: c.skip,
      now: now,
    );
  }

  /// Reads the fields of a message already known to be [intent]. Used by
  /// [read], and for messages the user pasted or recovered.
  static BillReading extract({
    required String sender,
    required String body,
    required BillIntent intent,
    SkipReason? skip,
    DateTime? now,
  }) {
    final clock = (now ?? DateTime.now()).toUtc();
    final bankKey = bankKeyOf(sender, body);
    final card = findCard(body);
    final found = amounts(body);
    final allDates = dates(body, clock);
    final exact = allDates.where((d) => d.relativeDays == null).toList();

    if (intent == BillIntent.payment) {
      // The paid amount: the first one that is not a limit, balance or due.
      final paid = found.where(
        (a) =>
            !a.isOther &&
            !a.isMin &&
            !_re(r'outstanding|\bdue\b|total').hasMatch(
              body.substring(
                _clamp(a.match.start - 24, 0, a.match.start),
                a.match.start,
              ),
            ),
      );
      final paidOn = exact.where((d) => !d.date.isAfter(clock));
      return BillReading(
        intent: intent,
        skip: skip,
        bankKey: bankKey,
        total: paid.isNotEmpty ? paid.first.match : null,
        dueDate: paidOn.isNotEmpty ? paidOn.first.match : null,
        card: card,
      );
    }

    FieldMatch? total;
    var totalUnsure = false;
    final labelled = found.where((a) => a.isTotal);
    if (labelled.isNotEmpty) {
      total = labelled.first.match;
    } else {
      final candidates =
          found.where((a) => !a.isMin && !a.isOther).toList()
            ..sort((a, b) => b.value.compareTo(a.value));
      if (candidates.isNotEmpty) {
        total = candidates.first.match;
        totalUnsure = candidates.length > 1;
      }
    }

    FieldMatch? min;
    for (final a in found) {
      if (a.isMin &&
          a.match.start != total?.start &&
          (total == null || a.value <= total.amount!)) {
        min = a.match;
        break;
      }
    }

    FieldMatch? date;
    var dateUnsure = false;
    final due = exact.where((d) => d.isDue);
    if (due.isNotEmpty) {
      date = due.first.match;
    } else {
      // No label next to a date. A statement date is never a guess for it.
      final rest = exact.where((d) => !d.isStatementDate).toList();
      if (rest.isNotEmpty) {
        date = rest.last.match;
        dateUnsure = rest.length > 1 || !_re(r'\bdue\b|\bpay').hasMatch(body);
      }
    }

    return BillReading(
      intent: intent,
      skip: skip,
      bankKey: bankKey,
      total: total,
      min: min,
      dueDate: date,
      card: card,
      totalUnsure: totalUnsure,
      dateUnsure: dateUnsure,
    );
  }
}

/// Where the last match of [re] in [s] ends, or -1.
int _lastIndex(RegExp re, String s) {
  var last = -1;
  for (final m in re.allMatches(s)) {
    last = m.end;
  }
  return last;
}

int _clamp(int v, int min, int max) => v < min ? min : (v > max ? max : v);
