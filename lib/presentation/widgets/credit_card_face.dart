import 'package:card_nudge/constants/popular_cards.dart';
import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// How urgent a card's next payment is. Drives the pill colour.
enum DueUrgency { overdue, soon, ok, none }

/// Parses a bank's `colorHex` ("#RRGGBB" / "RRGGBB"), or returns [fallback].
Color bankColorOf(BankModel? bank, {Color fallback = const Color(0xFF1D5BD6)}) {
  final hex = bank?.colorHex?.replaceFirst('#', '');
  if (hex == null || hex.isEmpty) return fallback;
  final value = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
  return value == null ? fallback : Color(value);
}

/// Where a card is in its billing cycle. Drives the colour of the strip.
enum CycleState {
  /// The next statement is about to be generated.
  arriving,

  /// The statement is out but no due/payment has been added yet.
  needsEntry,

  /// A due has been added and is waiting to be paid.
  pending,

  /// This cycle's payment is logged.
  paid,

  /// A due passed its date unpaid.
  overdue,
}

Color cycleStateColor(CycleState s) => switch (s) {
  CycleState.arriving => const Color(0xFF8AB4F8),
  CycleState.needsEntry => const Color(0xFFFFC857),
  CycleState.pending => Colors.white,
  CycleState.paid => const Color(0xFF7EE2A8),
  CycleState.overdue => const Color(0xFFFF8A80),
};

/// Same states, tuned for light/dark surfaces (the face colours above only
/// read on the dark card).
Color cycleStateSurfaceColor(BuildContext context, CycleState s) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (s) {
    CycleState.arriving =>
      dark ? const Color(0xFF8AB4F8) : const Color(0xFF3B6FD4),
    CycleState.needsEntry =>
      dark ? const Color(0xFFFFC857) : const Color(0xFFB87400),
    CycleState.pending => Theme.of(context).colorScheme.primary,
    CycleState.paid => dark ? const Color(0xFF7EE2A8) : const Color(0xFF1B8A4B),
    CycleState.overdue =>
      dark ? const Color(0xFFFF8A80) : const Color(0xFFC62828),
  };
}

String cycleStateLabel(CycleState s) => switch (s) {
  CycleState.arriving => 'Bill arriving',
  CycleState.needsEntry => 'Add bill',
  CycleState.pending => 'To pay',
  CycleState.paid => 'Paid',
  CycleState.overdue => 'Overdue',
};

/// [statement] is the most recent statement date; [payments] are this card's
/// payments (paid and unpaid).
CycleState cycleStateOf({
  required DateTime statement,
  required Iterable<PaymentModel> payments,
  DateTime? now,
}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final unpaid =
      payments.where((p) => !p.isPaid).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  if (unpaid.isNotEmpty) {
    final d = unpaid.first.dueDate;
    return DateTime(d.year, d.month, d.day).isBefore(today)
        ? CycleState.overdue
        : CycleState.pending;
  }
  final stmt = DateTime(statement.year, statement.month, statement.day);
  final next = DateTime(stmt.year, stmt.month + 1, stmt.day);
  if (next.difference(today).inDays <= 5) return CycleState.arriving;
  final paidThisCycle = payments.any(
    (p) => p.isPaid && !p.dueDate.isBefore(stmt),
  );
  return paidThisCycle ? CycleState.paid : CycleState.needsEntry;
}

/// What the billing strip on a card shows.
class CardBilling {
  const CardBilling({
    required this.statement,
    required this.due,
    required this.amount,
    required this.cycle,
    this.state = CycleState.pending,
  });

  final CycleState state;

  /// Pre-formatted, e.g. "25 Nov".
  final String statement;
  final String due;

  /// Pre-formatted amount due, e.g. "₹94,200"; null when nothing is due.
  final String? amount;

  /// 0..1: how far we are from the statement date to the due date.
  final double cycle;
}

/// The credit card as an object: bank gradient, bank logo, chip and network.
/// Design spec: docs/design/DESIGN_LANGUAGE.md ("Card face").
///
/// The colours here are deliberately not themed — a card looks like its bank
/// in light and dark.
class CreditCardFace extends StatelessWidget {
  const CreditCardFace({
    super.key,
    required this.card,
    this.bank,
    this.pillLabel,
    this.urgency = DueUrgency.none,
    this.height = 200,
    this.onTap,
    this.compact = false,
    this.autoDebit = false,
    this.peek = false,
    this.billing,
  });

  /// Widest a face is drawn; wider screens (web, tablets) centre it.
  static const maxWidth = 420.0;

  /// Height of a face that fills [available] width, up to [maxWidth].
  static double heightFor(double available) =>
      (available < maxWidth ? available : maxWidth) / 1.586;

  final CreditCardModel card;
  final BankModel? bank;

  /// Text of the status pill at the top-right ("Overdue 2d", "7 days"…).
  final String? pillLabel;
  final DueUrgency urgency;
  final double height;
  final VoidCallback? onTap;

  /// Compact faces (used when cards are stacked) hide the chip row.
  final bool compact;

  /// Shows the auto-debit mark next to the status pill.
  final bool autoDebit;

  /// A one-line strip (logo, name, pill) for cards stacked behind another.
  final bool peek;

  /// Statement → due strip along the bottom of the card (see [CardBilling]).
  final CardBilling? billing;

  @override
  Widget build(BuildContext context) {
    // A well-known card wears its own colour, otherwise the bank's.
    final style = findPopularCard(bank?.name, card.name);
    final flat = style?.flat ?? false;
    final base = style?.color ?? bankColorOf(bank);
    final dark = flat ? base : Color.lerp(base, Colors.black, 0.75)!;
    final networkPath = card.cardType.logoPath;

    if (peek) {
      return Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(14, 7, 14, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [base, dark],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Row(
            children: [
              BankLogo(bank: bank, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  card.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (pillLabel != null)
                _FacePill(label: pillLabel!, urgency: urgency),
            ],
          ),
        ),
      );
    }

    return Semantics(
      label: '${bank?.name ?? ''} ${card.name}, ending ${card.last4Digits}',
      button: onTap != null,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [base, dark],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 18,
              spreadRadius: -8,
              offset: Offset(0, 10),
            ),
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 5,
              offset: Offset(0, 2),
            ),
          ],
        ),
        // The shadow lives on the outer Container; the rounded clip keeps the
        // sheen and ring inside the corners (a Stack only clips to a
        // rectangle, which showed square corners behind the card).
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            stops: const [0, 0.4],
                            colors: [
                              Colors.white.withValues(alpha: flat ? 0.08 : 0.2),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _FineLines()),
                    ),
                  ),
                  // Upper right, clear of the network logo and billing strip.
                  Positioned(
                    right: 18,
                    top: 18,
                    child: IgnorePointer(
                      child: CustomPaint(
                        size: const Size(128, 92),
                        painter: _Origami(origamiIndexFor(card)),
                      ),
                    ),
                  ),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.0,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final tight = box.maxHeight < 215;
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            tight ? 10 : 14,
                            16,
                            tight ? 10 : 14,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  BankLogo(bank: bank),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          bank?.name ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                            height: 1.2,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          card.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            height: 1.25,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (autoDebit) ...[
                                    const SizedBox(width: 8),
                                    const Tooltip(
                                      message: 'Auto-debit on',
                                      child: Icon(
                                        Icons.auto_mode_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                  if (pillLabel != null) ...[
                                    const SizedBox(width: 8),
                                    _FacePill(
                                      label: pillLabel!,
                                      urgency: urgency,
                                    ),
                                  ],
                                ],
                              ),
                              const Spacer(),
                              if (!compact)
                                Row(
                                  children: [
                                    _Chip(silver: style?.silverChip ?? false),
                                    const SizedBox(width: 14),
                                    const _Contactless(),
                                  ],
                                ),
                              // Chip mid-card, number and network at the foot.
                              if (!compact) const Spacer(),
                              SizedBox(height: compact ? 0 : (tight ? 4 : 10)),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: _CardNumber(last4: card.last4Digits),
                                  ),
                                  if (networkPath.isNotEmpty)
                                    _NetworkMark(card.cardType),
                                ],
                              ),
                              if (billing != null) ...[
                                SizedBox(height: tight ? 6 : 10),
                                _BillingStrip(
                                  billing: billing!,
                                  urgency: urgency,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BankLogo extends StatelessWidget {
  const BankLogo({this.bank, this.size = 34, this.radius = 9});
  final BankModel? bank;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = bank?.logoPath;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size > 28 ? 3 : 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
      child:
          path != null && path.isNotEmpty
              ? SvgPicture.asset(
                path,
                fit: BoxFit.contain,
                placeholderBuilder:
                    (_) => const Icon(
                      Icons.account_balance,
                      size: 18,
                      color: Colors.black54,
                    ),
              )
              : const Icon(
                Icons.account_balance,
                size: 18,
                color: Colors.black54,
              ),
    );
  }
}

class _FacePill extends StatelessWidget {
  const _FacePill({required this.label, required this.urgency});
  final String label;
  final DueUrgency urgency;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (urgency) {
      DueUrgency.overdue => (const Color(0xFFFF5C50), Colors.white),
      DueUrgency.soon => (const Color(0xFFFFB224), const Color(0xFF2A1C00)),
      _ => (Colors.white.withValues(alpha: 0.2), Colors.white),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          height: 1.2,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// Hairline rings spreading from below the bottom-right corner, like the
/// engraved pattern on a real card.
class _FineLines extends CustomPainter {
  const _FineLines();

  @override
  void paint(Canvas canvas, Size size) {
    final p =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.05)
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke;
    final centre = Offset(size.width * 0.85, size.height * 1.2);
    // Far enough to reach the opposite (top-left) corner.
    final reach = centre.distance;
    for (var r = 7.0; r < reach; r += 7) {
      canvas.drawCircle(centre, r, p);
    }
  }

  @override
  bool shouldRepaint(_FineLines oldDelegate) => false;
}

int _cardSeed(CreditCardModel card) =>
    // Not `String.hashCode`, which may change between runs.
    '${card.name.trim().toLowerCase()}|${card.last4Digits}'.codeUnits.fold(
      7,
      (h, unit) => (h * 31 + unit) % 100003,
    );

/// Faint folded-paper figures. Each facet gets its own shade of white, as if
/// light caught the folds differently. (shade, corners) on a 100 x 72 sheet,
/// painted back to front.
const _origami = <List<(double, List<(double, double)>)>>[
  // crane
  [
    (0.045, [(44, 47), (60, 47), (70, 2)]),
    (0.070, [(70, 2), (60, 47), (66, 34)]),
    (0.060, [(58, 47), (99, 14), (52, 58)]),
    (0.035, [(52, 58), (99, 14), (46, 64)]),
    (0.075, [(38, 47), (10, 17), (44, 59)]),
    (0.040, [(10, 17), (48, 62), (44, 59)]),
    (0.090, [(10, 17), (17, 21), (0, 30)]),
    (0.090, [(32, 47), (24, 4), (50, 47)]),
    (0.055, [(24, 4), (64, 47), (50, 47)]),
    (0.035, [(32, 47), (50, 47), (48, 70)]),
    (0.065, [(50, 47), (64, 47), (48, 70)]),
  ],
  // boat
  [
    (0.045, [(50, 4), (22, 44), (50, 44)]),
    (0.080, [(50, 4), (50, 44), (78, 44)]),
    (0.070, [(2, 36), (22, 44), (30, 66)]),
    (0.035, [(22, 44), (50, 44), (30, 66)]),
    (0.055, [(50, 44), (30, 66), (70, 66)]),
    (0.040, [(50, 44), (70, 66), (78, 44)]),
    (0.075, [(98, 36), (78, 44), (70, 66)]),
  ],
  // plane
  [
    (0.080, [(2, 34), (98, 4), (40, 44)]),
    (0.045, [(40, 44), (98, 4), (62, 68)]),
    (0.030, [(40, 44), (46, 62), (98, 4)]),
    (0.065, [(40, 44), (46, 62), (30, 54)]),
  ],
  // butterfly
  [
    (0.075, [(50, 34), (6, 4), (18, 36)]),
    (0.040, [(50, 34), (18, 36), (6, 4)]),
    (0.055, [(50, 34), (18, 36), (12, 66)]),
    (0.035, [(50, 34), (12, 66), (42, 58)]),
    (0.050, [(50, 34), (94, 4), (82, 36)]),
    (0.080, [(50, 34), (82, 36), (88, 66)]),
    (0.040, [(50, 34), (88, 66), (58, 58)]),
    (0.090, [(48, 18), (52, 18), (50, 56)]),
  ],
  // fox
  [
    (0.075, [(12, 4), (38, 22), (16, 36)]),
    (0.045, [(88, 4), (62, 22), (84, 36)]),
    (0.055, [(16, 36), (38, 22), (50, 40)]),
    (0.035, [(84, 36), (62, 22), (50, 40)]),
    (0.065, [(38, 22), (62, 22), (50, 40)]),
    (0.085, [(16, 36), (50, 40), (50, 68)]),
    (0.045, [(84, 36), (50, 40), (50, 68)]),
  ],
  // fish
  [
    (0.070, [(6, 36), (40, 10), (46, 36)]),
    (0.040, [(6, 36), (46, 36), (40, 62)]),
    (0.055, [(40, 10), (72, 36), (46, 36)]),
    (0.080, [(40, 62), (46, 36), (72, 36)]),
    (0.060, [(72, 36), (96, 14), (86, 36)]),
    (0.035, [(72, 36), (86, 36), (96, 58)]),
    (0.090, [(18, 32), (24, 28), (24, 36)]),
  ],
];

/// Which figure a card wears. It looks random, but the same card always gets
/// the same one.
int origamiIndexFor(CreditCardModel card) =>
    _cardSeed(card) % _origami.length;

class _Origami extends CustomPainter {
  const _Origami(this.index);
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 100, sy = size.height / 72;
    final crease =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.07)
          ..strokeWidth = 0.8
          ..style = PaintingStyle.stroke;
    for (final (shade, corners) in _origami[index]) {
      final path =
          Path()..addPolygon([
            for (final (x, y) in corners) Offset(x * sx, y * sy),
          ], true);
      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: shade),
      );
      canvas.drawPath(path, crease);
    }
  }

  @override
  bool shouldRepaint(_Origami oldDelegate) => oldDelegate.index != index;
}

/// An EMV chip: a metal plate with its contact pads cut into it.
class _Chip extends StatelessWidget {
  const _Chip({required this.silver});
  final bool silver;

  @override
  Widget build(BuildContext context) {
    final metal =
        silver
            ? const [Color(0xFFF1F2F4), Color(0xFFA9ADB3), Color(0xFFDADCE0)]
            : const [Color(0xFFF8E3A0), Color(0xFFC29A45), Color(0xFFEFD079)];
    return Container(
      width: 42,
      height: 32,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          colors: metal,
          stops: const [0, 0.55, 1],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: CustomPaint(
        painter: _ChipContacts(
          silver ? const Color(0xFF4A4D52) : const Color(0xFF6B4A0C),
        ),
      ),
    );
  }
}

class _ChipContacts extends CustomPainter {
  const _ChipContacts(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p =
        Paint()
          ..color = color.withValues(alpha: 0.75)
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke;
    final w = size.width, h = size.height;
    // The centre pad, then the lines separating the six outer contacts.
    final centre = RRect.fromLTRBR(
      w * .33,
      h * .2,
      w * .67,
      h * .8,
      const Radius.circular(5),
    );
    canvas.drawRRect(centre, p);
    canvas.drawLine(Offset(w * .5, 0), Offset(w * .5, h * .2), p);
    canvas.drawLine(Offset(w * .5, h * .8), Offset(w * .5, h), p);
    for (final y in [h * .36, h * .64]) {
      canvas.drawLine(Offset(0, y), Offset(w * .33, y), p);
      canvas.drawLine(Offset(w * .67, y), Offset(w, y), p);
    }
  }

  @override
  bool shouldRepaint(_ChipContacts oldDelegate) => oldDelegate.color != color;
}

/// The contactless mark: four widening waves.
class _Contactless extends StatelessWidget {
  const _Contactless();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 20,
    height: 26,
    child: CustomPaint(painter: _Waves()),
  );
}

class _Waves extends CustomPainter {
  const _Waves();

  @override
  void paint(Canvas canvas, Size size) {
    final p =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
    // Arcs share a centre left of the box, so they fan out to the right.
    final centre = Offset(-4, size.height / 2);
    for (var i = 0; i < 4; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: 8.0 + i * 5),
        -0.62,
        1.24,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_Waves oldDelegate) => false;
}

class _CardNumber extends StatelessWidget {
  const _CardNumber({required this.last4});
  final String last4;

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Color(0x73000000), offset: Offset(0, 1))];
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            const TextSpan(
              text: '••••   ••••   ••••   ',
              style: TextStyle(color: Colors.white70),
            ),
            TextSpan(text: last4),
          ],
        ),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          letterSpacing: 2,
          fontWeight: FontWeight.w500,
          fontFeatures: [FontFeature.tabularFigures()],
          shadows: shadow,
        ),
      ),
    );
  }
}

class _BillingStrip extends StatelessWidget {
  const _BillingStrip({required this.billing, required this.urgency});
  final CardBilling billing;
  final DueUrgency urgency;

  @override
  Widget build(BuildContext context) {
    final bar = cycleStateColor(billing.state);
    Widget cell(
      String label,
      String value, {
      bool end = false,
      bool big = false,
    }) {
      return Column(
        crossAxisAlignment:
            end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 9.5,
              letterSpacing: 0.8,
              height: 1.2,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: Colors.white,
              fontSize: big ? 17 : 14,
              height: 1.2,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              cell('Statement', billing.statement),
              cell('Due', billing.due),
              cell(
                billing.state == CycleState.paid ? 'This cycle' : 'Amount due',
                billing.amount ??
                    switch (billing.state) {
                      CycleState.needsEntry => 'Add bill',
                      CycleState.paid => 'Paid',
                      _ => '—',
                    },
                end: true,
                big: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, c) {
              final x = c.maxWidth * billing.cycle.clamp(0.0, 1.0);
              return SizedBox(
                height: 10,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Container(
                      width: x,
                      height: 4,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Positioned(
                      left: (x - 5).clamp(0.0, c.maxWidth - 10),
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: bar,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The card network's logo. AMEX's mark is a square, so it gets its own size.
class _NetworkMark extends StatelessWidget {
  const _NetworkMark(this.type);
  final CardType type;

  @override
  Widget build(BuildContext context) {
    final path = type.logoPath;
    if (type == CardType.AMEX) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SvgPicture.asset(path, width: 34, height: 34),
      );
    }
    return SvgPicture.asset(
      path,
      height: type == CardType.MasterCard ? 30 : 22,
      width: 56,
      alignment: Alignment.centerRight,
    );
  }
}
