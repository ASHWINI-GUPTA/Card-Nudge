import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/hive/models/bank_model.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../helper/app_localizations_extension.dart';
import '../../helper/date_extension.dart';

/// Empty state for the Dues tab when every active card is paid up.
///
/// Scrollable on purpose so pull-to-refresh keeps working, and drawn in code
/// so it never depends on a bitmap asset.
class AllDuesClearWidget extends StatelessWidget {
  final List<CreditCardModel> cards;
  final List<BankModel> banks;
  final VoidCallback onAddDue;

  /// How many upcoming statements to list.
  static const _maxStatements = 3;

  const AllDuesClearWidget({
    super.key,
    required this.cards,
    required this.banks,
    required this.onAddDue,
  });

  static const _successLight = Color(0xFF2E7D32);
  static const _successDark = Color(0xFF81C784);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final success = isDark ? _successDark : _successLight;
    final statements = _upcomingStatements();

    return LayoutBuilder(
      builder: (context, constraints) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 96),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 128),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // The badge keeps a mid green in both themes so the white
                  // check stays readable; the halo uses the theme tone.
                  _CelebrationBadge(
                    color: isDark ? const Color(0xFF43A047) : _successLight,
                    haloColor: success,
                  ),
                  const SizedBox(height: 28),
                  Text(
                    context.l10n.allDuesClearTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      context.l10n.allDuesClearSubtitle(cards.length),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (statements.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _NextStatementsCard(statements: statements),
                  ],
                  const SizedBox(height: 24),
                  FilledButton.tonalIcon(
                    onPressed: onAddDue,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(220, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text(
                      context.l10n.addPaymentButton,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<_Statement> _upcomingStatements() {
    final today = DateTime.now().calendarDate;
    final result = <_Statement>[];
    for (final card in cards) {
      // billingDate is the current cycle; roll it forward if it has passed.
      var next = card.billingDate.calendarDate;
      var guard = 0;
      while (next.isBefore(today) && guard++ < 24) {
        next = next.nextMonthlyCycleDate();
      }
      final bank = banks.where((b) => b.id == card.bankId).firstOrNull;
      result.add(
        _Statement(
          card: card,
          bank: bank,
          date: next,
          daysAway: next.differenceInDaysCeil(today),
        ),
      );
    }
    result.sort((a, b) => a.date.compareTo(b.date));
    return result.take(_maxStatements).toList();
  }
}

class _Statement {
  final CreditCardModel card;
  final BankModel? bank;
  final DateTime date;
  final int daysAway;

  const _Statement({
    required this.card,
    required this.bank,
    required this.date,
    required this.daysAway,
  });
}

/// Check badge with a soft halo and a ring of confetti.
class _CelebrationBadge extends StatelessWidget {
  final Color color;
  final Color haloColor;

  const _CelebrationBadge({required this.color, required this.haloColor});

  static const _size = 168.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final confettiColors = [
      theme.colorScheme.primary,
      const Color(0xFFFFB300),
      const Color(0xFFEC407A),
      color,
      const Color(0xFF29B6F6),
      const Color(0xFFAB47BC),
    ];

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final badgeScale = Curves.easeOutBack.transform(
          (t * 1.4).clamp(0.0, 1.0),
        );
        return SizedBox(
          width: _size,
          height: _size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Halo
              Container(
                width: _size * (0.75 + 0.25 * t),
                height: _size * (0.75 + 0.25 * t),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      haloColor.withValues(alpha: 0.22),
                      haloColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              // Confetti drifting out from the badge
              for (var i = 0; i < 10; i++)
                _confetti(i, t, confettiColors[i % confettiColors.length]),
              // Badge
              Transform.scale(
                scale: badgeScale,
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(color, Colors.white, 0.15)!,
                        color,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.28),
                        blurRadius: 28,
                        spreadRadius: -6,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 52,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _confetti(int i, double t, Color color) {
    // Fixed layout (no randomness) so the badge looks the same every time.
    final angle = (i / 10) * 2 * math.pi - math.pi / 2 + (i.isEven ? 0.15 : -0.1);
    final radius = (i.isEven ? 70.0 : 58.0) * (0.55 + 0.45 * t);
    final isDot = i % 3 == 0;
    final w = isDot ? 7.0 : 10.0;
    final h = isDot ? 7.0 : 4.0;
    return Transform.translate(
      offset: Offset(math.cos(angle) * radius, math.sin(angle) * radius),
      child: Opacity(
        opacity: t,
        child: Transform.rotate(
          angle: angle + i,
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(isDot ? 4 : 2),
            ),
          ),
        ),
      ),
    );
  }
}

class _NextStatementsCard extends StatelessWidget {
  final List<_Statement> statements;

  const _NextStatementsCard({required this.statements});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_note_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  context.l10n.nextStatementsTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < statements.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                ),
              _StatementRow(statement: statements[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatementRow extends StatelessWidget {
  final _Statement statement;

  const _StatementRow({required this.statement});

  Color _bankColor(ThemeData theme) {
    final hex = statement.bank?.colorHex?.replaceFirst('#', '');
    final value = hex == null ? null : int.tryParse(hex, radix: 16);
    if (value == null) return theme.colorScheme.primary;
    return Color(hex!.length <= 6 ? 0xFF000000 | value : value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final baseColor = _bankColor(theme);
    // Dark bank brand colours (e.g. SBI green) vanish on a dark surface.
    final bankColor =
        isDark ? Color.lerp(baseColor, Colors.white, 0.45)! : baseColor;
    final bank = statement.bank;
    final initials =
        (bank?.code?.isNotEmpty ?? false)
            ? bank!.code!.substring(0, math.min(2, bank.code!.length))
            : (bank?.name.isNotEmpty ?? false)
            ? bank!.name.substring(0, 1)
            : '•';
    final isSoon = statement.daysAway <= 3;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: bankColor.withValues(alpha: 0.15),
            child: Text(
              initials.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: bankColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statement.card.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [
                    if (bank != null) bank.name,
                    '•• ${statement.card.last4Digits}',
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                DateFormat('d MMM').format(statement.date),
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                context.l10n.statementInDays(statement.daysAway),
                style: theme.textTheme.bodySmall?.copyWith(
                  color:
                      isSoon
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                  fontWeight: isSoon ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
