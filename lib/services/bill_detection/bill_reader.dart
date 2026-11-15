/// Built-in reader for Indian credit-card SMS / bank-app notifications.
///
/// Pure Dart (no Flutter / Hive imports) so it can be unit tested against a
/// corpus of real-world messages. It replaces the old template engine: no
/// user configuration is required for common formats, and odd formats are
/// handled by [LearnedAnchors] captured when the user taps a value in the
/// review sheet.
library;

enum BillIntent { statement, reminder, payment, ignore }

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

/// Words that appear right before each value, learned from one user
/// correction. Matching is case-insensitive.
class LearnedAnchors {
  final String? total;
  final String? min;
  final String? date;
  final String? card;

  const LearnedAnchors({this.total, this.min, this.date, this.card});

  bool get isEmpty =>
      (total == null || total!.isEmpty) &&
      (min == null || min!.isEmpty) &&
      (date == null || date!.isEmpty) &&
      (card == null || card!.isEmpty);
}

class BillReading {
  final BillIntent intent;
  final String? bankKey;
  final FieldMatch? total;
  final FieldMatch? min;
  final FieldMatch? dueDate;
  final FieldMatch? card;

  /// True when at least one field was found through a learned format.
  final bool usedLearnedFormat;

  const BillReading({
    required this.intent,
    this.bankKey,
    this.total,
    this.min,
    this.dueDate,
    this.card,
    this.usedLearnedFormat = false,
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
    'sbi': ['sbicrd', 'sbicard', 'sbiinb', 'sbi card', 'sbi'],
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

  // ---------------------------------------------------------------- Intent

  static final _otp = RegExp(
    r'\botp\b|one[- ]time password|verification code',
    caseSensitive: false,
  );
  static final _payment = RegExp(
    r'(payment|amount) of .{0,40}(received|credited)|received (your )?payment|'
    r'thank you for (your|the) payment|payment .{0,70}(successful|was received)',
    caseSensitive: false,
  );
  static final _noise = RegExp(
    r'(spent|debited|txn|transaction).{0,60}\bat\b|cashback|offer|pre-?approved|upgrade now',
    caseSensitive: false,
  );
  static final _statement = RegExp(
    r'statement|e-?statement|bill (is )?generated',
    caseSensitive: false,
  );
  static final _reminder = RegExp(
    r'\bdue\b|\btad\b|\bmad\b|pay by|auto ?pay',
    caseSensitive: false,
  );

  static BillIntent classify(String text) {
    if (_otp.hasMatch(text)) return BillIntent.ignore;
    if (_payment.hasMatch(text)) return BillIntent.payment;
    if (_noise.hasMatch(text)) return BillIntent.ignore;
    if (_statement.hasMatch(text)) return BillIntent.statement;
    if (_reminder.hasMatch(text)) return BillIntent.reminder;
    return BillIntent.ignore;
  }

  // ---------------------------------------------------------------- Amounts

  static final _currencyAmount = RegExp(
    r'(?:₹|INR|Rs\.?)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );
  static final _bareNumber = RegExp(r'([0-9][0-9,]*(?:\.[0-9]{1,2})?)');
  static final _minLabel = RegExp(r'\bmin|\bmad\b|minimum');
  static final _totalLabel = RegExp(
    r'total|\btad\b|amt due|amount due|payable|outstanding|payment of|bill of',
  );

  static double? parseAmount(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[^0-9.,]'), '')
        .replaceAll(RegExp(r'^[.,]+|[.,]+$'), '')
        .replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  static List<_LabelledAmount> _findAmounts(String t) {
    final out = <_LabelledAmount>[];
    for (final m in _currencyAmount.allMatches(t)) {
      final value = parseAmount(m.group(1)!);
      if (value == null) continue;
      final start = m.start + m.group(0)!.lastIndexOf(m.group(1)!);
      final before =
          t.substring(_clampInt(m.start - 24, t.length), m.start).toLowerCase();
      final tail14 = before.substring(_clampInt(before.length - 14, before.length));
      final tail22 = before.substring(_clampInt(before.length - 22, before.length));
      final isMin = _minLabel.hasMatch(tail14);
      final isTotal = !isMin && _totalLabel.hasMatch(tail22);
      out.add(_LabelledAmount(
        FieldMatch(amount: value, start: start, end: start + m.group(1)!.length),
        isMin: isMin,
        isTotal: isTotal,
      ));
    }
    return out;
  }

  // ---------------------------------------------------------------- Dates

  static const _months = [
    'jan', 'feb', 'mar', 'apr', 'may', 'jun',
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
  ];
  static final _numericDate =
      RegExp(r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})\b');
  static final _textDate = RegExp(
    r'\b(\d{1,2})[-\s]?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?(?:[-,\s]+(\d{4}|\d{2})\b)?',
    caseSensitive: false,
  );
  static final _dueLabel = RegExp(r'due|\bby\b|pay', caseSensitive: false);

  static List<_DateHit> _findDates(String t, DateTime now, [int offset = 0]) {
    final out = <_DateHit>[];
    for (final m in _numericDate.allMatches(t)) {
      final d = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      if (mo < 1 || mo > 12 || d < 1 || d > 31) continue;
      out.add(_DateHit(DateTime.utc(y, mo, d), m.start + offset, m.end + offset));
    }
    for (final m in _textDate.allMatches(t)) {
      final d = int.parse(m.group(1)!);
      final mo = _months.indexOf(m.group(2)!.toLowerCase()) + 1;
      if (d < 1 || d > 31) continue;
      int y;
      if (m.group(3) != null) {
        y = int.parse(m.group(3)!);
        if (y < 100) y += 2000;
      } else {
        y = _inferYear(d, mo, now);
      }
      out.add(_DateHit(DateTime.utc(y, mo, d), m.start + offset, m.end + offset));
    }
    for (final h in out) {
      final local = h.start - offset;
      final before = t.substring(_clampInt(local - 22, t.length), local);
      h.nearDueWord = _dueLabel.hasMatch(before);
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  /// A date without a year is assumed to be the next occurrence (allowing
  /// for dates up to 30 days in the past, e.g. a late reminder).
  static int _inferYear(int day, int month, DateTime now) {
    var y = now.year;
    final candidate = DateTime.utc(y, month, day);
    if (candidate.isBefore(now.subtract(const Duration(days: 30)))) y++;
    return y;
  }

  /// Parses a date that starts at [start] in [text] (used when the user taps
  /// a word in the review sheet; the date may span several words).
  static FieldMatch? dateAt(String text, int start, {DateTime? now}) {
    final end = _clampInt(start + 16, text.length);
    final hits = _findDates(text.substring(start, end), now ?? DateTime.now(), start);
    if (hits.isEmpty) return null;
    final h = hits.first;
    return FieldMatch(date: h.date, start: h.start, end: h.end);
  }

  // ---------------------------------------------------------------- Card

  static final _card = RegExp(
    r'(?:\bxx+|\*{2,}|\bx|ending(?:\s+(?:with|in))?)\s*(\d{4})\b',
    caseSensitive: false,
  );

  static FieldMatch? _findCard(String t) {
    final m = _card.firstMatch(t);
    if (m == null) return null;
    final start = m.start + m.group(0)!.lastIndexOf(m.group(1)!);
    return FieldMatch(last4: m.group(1), start: start, end: start + 4);
  }

  // ---------------------------------------------------------------- Learned

  /// The 1–2 words right before [start], lower-cased. This is what gets
  /// stored when the user teaches a value; it is never shown for editing.
  static String anchorBefore(String text, int start) {
    final before = text.substring(_clampInt(start - 30, text.length), start);
    final words = before
        .replaceAll(RegExp(r'[^A-Za-z\s.:/]+$'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final tail = words.length > 2 ? words.sublist(words.length - 2) : words;
    return tail
        .join(' ')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z\s.:/]'), '')
        .trim();
  }

  static FieldMatch? _byAnchor(
    String t,
    String? anchor,
    _Kind kind,
    DateTime now,
  ) {
    if (anchor == null || anchor.isEmpty) return null;
    final i = t.toLowerCase().indexOf(anchor);
    if (i < 0) return null;
    final from = i + anchor.length;
    final to = _clampInt(from + 32, t.length);
    final window = t.substring(from, to);
    switch (kind) {
      case _Kind.date:
        final hits = _findDates(window, now, from);
        if (hits.isEmpty) return null;
        return FieldMatch(date: hits.first.date, start: hits.first.start, end: hits.first.end);
      case _Kind.card:
        final m = RegExp(r'(\d{4})').firstMatch(window);
        if (m == null) return null;
        return FieldMatch(last4: m.group(1), start: from + m.start, end: from + m.end);
      case _Kind.amount:
        final m = _bareNumber.firstMatch(window);
        if (m == null) return null;
        final v = parseAmount(m.group(1)!);
        if (v == null) return null;
        return FieldMatch(amount: v, start: from + m.start, end: from + m.end);
    }
  }

  // ---------------------------------------------------------------- Read

  static BillReading read({
    required String sender,
    required String body,
    LearnedAnchors? Function(String bankKey)? learnedFor,
    DateTime? now,
  }) {
    final clock = (now ?? DateTime.now()).toUtc();
    final bankKey = bankKeyOf(sender, body);
    final intent = classify(body);
    if (intent == BillIntent.ignore) {
      return BillReading(intent: intent, bankKey: bankKey);
    }

    FieldMatch? total, min, date, card;
    var usedLearned = false;
    final learned = bankKey != null ? learnedFor?.call(bankKey) : null;
    if (learned != null && !learned.isEmpty) {
      total = _byAnchor(body, learned.total, _Kind.amount, clock);
      min = _byAnchor(body, learned.min, _Kind.amount, clock);
      date = _byAnchor(body, learned.date, _Kind.date, clock);
      card = _byAnchor(body, learned.card, _Kind.card, clock);
      usedLearned = total != null || min != null || date != null || card != null;
    }

    final amounts = _findAmounts(body);
    if (total == null) {
      final labelled = amounts.where((a) => a.isTotal);
      if (labelled.isNotEmpty) {
        total = labelled.first.match;
      } else {
        final candidates = amounts.where((a) => !a.isMin).toList()
          ..sort((a, b) => b.match.amount!.compareTo(a.match.amount!));
        if (candidates.isNotEmpty) total = candidates.first.match;
      }
    }
    if (min == null) {
      for (final a in amounts) {
        if (a.isMin && a.match.start != total?.start) {
          min = a.match;
          break;
        }
      }
    }
    if (date == null) {
      final dates = _findDates(body, clock);
      if (dates.isNotEmpty) {
        final near = dates.where((d) => d.nearDueWord);
        final h = near.isNotEmpty ? near.first : dates.last;
        date = FieldMatch(date: h.date, start: h.start, end: h.end);
      }
    }
    card ??= _findCard(body);

    return BillReading(
      intent: intent,
      bankKey: bankKey,
      total: total,
      min: min,
      dueDate: date,
      card: card,
      usedLearnedFormat: usedLearned,
    );
  }
}

enum _Kind { amount, date, card }

class _LabelledAmount {
  final FieldMatch match;
  final bool isMin;
  final bool isTotal;
  _LabelledAmount(this.match, {required this.isMin, required this.isTotal});
}

class _DateHit {
  final DateTime date;
  final int start;
  final int end;
  bool nearDueWord = false;
  _DateHit(this.date, this.start, this.end);
}

int _clampInt(int v, int max) => v < 0 ? 0 : (v > max ? max : v);
