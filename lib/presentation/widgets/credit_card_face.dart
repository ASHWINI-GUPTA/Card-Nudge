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
    final base = bankColorOf(bank);
    final dark = Color.lerp(base, Colors.black, 0.75)!;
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
                              Colors.white.withValues(alpha: 0.2),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -70,
                    bottom: -90,
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.07),
                          width: 30,
                        ),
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
                                    const _Chip(),
                                    const SizedBox(width: 10),
                                    const Icon(
                                      Icons.contactless_outlined,
                                      color: Colors.white70,
                                      size: 22,
                                    ),
                                    const Spacer(),
                                    if (networkPath.isNotEmpty)
                                      _NetworkMark(card.cardType),
                                  ],
                                ),
                              SizedBox(height: compact ? 0 : (tight ? 4 : 10)),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: _CardNumber(last4: card.last4Digits),
                                  ),
                                  if (compact && networkPath.isNotEmpty)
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

class _Chip extends StatelessWidget {
  const _Chip();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 30,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: const LinearGradient(
          colors: [Color(0xFFF6DC8C), Color(0xFFC9A24B), Color(0xFFF0D27A)],
          stops: [0, 0.55, 1],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: const Color(0x735A3C00)),
      ),
      child: CustomPaint(painter: _ChipLines()),
    );
  }
}

class _ChipLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p =
        Paint()
          ..color = const Color(0x665A3C00)
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, size.height * .33),
      Offset(size.width, size.height * .33),
      p,
    );
    canvas.drawLine(
      Offset(0, size.height * .67),
      Offset(size.width, size.height * .67),
      p,
    );
    canvas.drawLine(
      Offset(size.width * .36, 0),
      Offset(size.width * .36, size.height),
      p,
    );
    canvas.drawLine(
      Offset(size.width * .64, 0),
      Offset(size.width * .64, size.height),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
