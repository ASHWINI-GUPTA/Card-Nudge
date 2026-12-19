import 'dart:math' as math;

import 'package:flutter/material.dart';

enum CardNudgeGraphicType {
  logo,
  emptyCards,
  duesPaidCelebration,
  spendAnalytics,
  dueDateNudge,
  cardPerks,
  archivedCards,
}

extension CardNudgeGraphicTypeExtension on CardNudgeGraphicType {
  /// Only the logo is a bitmap; every other graphic is drawn in code (see
  /// [_DrawnGraphic]) so it can't go missing and follows the theme.
  String get assetPath => 'assets/icons/card_nudge.png';

  bool get isSvg => false;
}

/// Renders a Card Nudge graphic: the app logo, or a drawn illustration.
class AppGraphicWidget extends StatelessWidget {
  final CardNudgeGraphicType type;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;
  final bool withShadow;

  const AppGraphicWidget({
    super.key,
    required this.type,
    this.width = 180,
    this.height = 180,
    this.fit = BoxFit.contain,
    this.borderRadius = 24,
    this.withShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final size = math.min(width ?? 180, height ?? 180);

    if (type != CardNudgeGraphicType.logo) {
      return SizedBox(
        width: width,
        height: height,
        child: Center(child: _DrawnGraphic(type: type, size: size)),
      );
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow:
            withShadow
                ? [
                  BoxShadow(
                    color:
                        isDark
                            ? Colors.black.withValues(alpha: 0.45)
                            : theme.colorScheme.primary.withValues(alpha: 0.12),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                    spreadRadius: 1,
                  ),
                ]
                : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.asset(
          type.assetPath,
          width: width,
          height: height,
          fit: fit,
          errorBuilder:
              (context, error, stackTrace) => Icon(
                Icons.credit_card_rounded,
                size: size * 0.6,
                color: theme.colorScheme.primary,
              ),
        ),
      ),
    );
  }
}

enum _Decoration { cards, confetti, bars, rings, sparkles, stack }

class _GraphicStyle {
  final Color color;
  final IconData icon;
  final _Decoration decoration;

  const _GraphicStyle(this.color, this.icon, this.decoration);
}

const _styles = <CardNudgeGraphicType, _GraphicStyle>{
  CardNudgeGraphicType.emptyCards: _GraphicStyle(
    Color(0xFF1E88E5),
    Icons.add_card_rounded,
    _Decoration.cards,
  ),
  CardNudgeGraphicType.duesPaidCelebration: _GraphicStyle(
    Color(0xFF43A047),
    Icons.check_rounded,
    _Decoration.confetti,
  ),
  CardNudgeGraphicType.spendAnalytics: _GraphicStyle(
    Color(0xFF7E57C2),
    Icons.insights_rounded,
    _Decoration.bars,
  ),
  CardNudgeGraphicType.dueDateNudge: _GraphicStyle(
    Color(0xFFFB8C00),
    Icons.notifications_active_rounded,
    _Decoration.rings,
  ),
  CardNudgeGraphicType.cardPerks: _GraphicStyle(
    Color(0xFFD81B60),
    Icons.card_giftcard_rounded,
    _Decoration.sparkles,
  ),
  CardNudgeGraphicType.archivedCards: _GraphicStyle(
    Color(0xFF607D8B),
    Icons.inventory_2_rounded,
    _Decoration.stack,
  ),
};

/// Glow + gradient badge + icon, with a decoration that hints at the screen.
/// Everything is proportional to [size], so it works from a 72px dashboard
/// tile up to a 180px empty state.
class _DrawnGraphic extends StatelessWidget {
  final CardNudgeGraphicType type;
  final double size;

  const _DrawnGraphic({required this.type, required this.size});

  @override
  Widget build(BuildContext context) {
    final style = _styles[type]!;
    final color = style.color;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = size;
    final badge = s * 0.54;

    final behind = <Widget>[];
    final around = <Widget>[];
    switch (style.decoration) {
      case _Decoration.cards:
        behind.addAll([
          _card(s, Offset(-s * 0.17, -s * 0.13), -0.26, color, isDark, 0.55),
          _card(
            s,
            Offset(s * 0.17, -s * 0.07),
            0.20,
            const Color(0xFF26A69A),
            isDark,
            0.7,
          ),
        ]);
      case _Decoration.stack:
        behind.addAll([
          for (var i = 0; i < 3; i++)
            _card(
              s,
              Offset(0, -s * (0.27 - i * 0.07)),
              0,
              color,
              isDark,
              0.25 + i * 0.2,
              widthFactor: 0.40 + i * 0.08,
            ),
        ]);
      case _Decoration.confetti:
        around.addAll(_confetti(s, color));
      case _Decoration.bars:
        around.addAll(_bars(s, color));
      case _Decoration.rings:
        behind.addAll([
          for (final (f, a) in [(0.92, 0.10), (0.74, 0.20)])
            Container(
              width: s * f,
              height: s * f,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: a * (isDark ? 1.6 : 1)),
                  width: math.max(1.5, s * 0.018),
                ),
              ),
            ),
        ]);
      case _Decoration.sparkles:
        around.addAll(_sparkles(s, color));
    }

    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Glow
          Container(
            width: s,
            height: s,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  color.withValues(alpha: isDark ? 0.26 : 0.18),
                  color.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          ...behind,
          // Badge
          Container(
            width: badge,
            height: badge,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(color, Colors.white, 0.18)!, color],
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.22),
                  blurRadius: s * 0.22,
                  spreadRadius: -s * 0.06,
                  offset: Offset(0, s * 0.07),
                ),
              ],
            ),
            child: Icon(style.icon, color: Colors.white, size: badge * 0.54),
          ),
          ...around,
        ],
      ),
    );
  }

  /// A small credit card shape peeking out from behind the badge.
  static Widget _card(
    double s,
    Offset offset,
    double angle,
    Color color,
    bool isDark,
    double strength, {
    double widthFactor = 0.46,
  }) {
    final w = s * widthFactor;
    final h = s * 0.29;
    final fill =
        Color.lerp(color, isDark ? Colors.black : Colors.white, 1 - strength)!;
    return Transform.translate(
      offset: offset,
      child: Transform.rotate(
        angle: angle,
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(s * 0.04),
          ),
          alignment: Alignment.topCenter,
          padding: EdgeInsets.only(top: h * 0.22),
          // Magnetic stripe
          child: Container(
            height: h * 0.14,
            color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.45),
          ),
        ),
      ),
    );
  }

  static List<Widget> _confetti(double s, Color color) {
    const palette = [
      Color(0xFF1E88E5),
      Color(0xFFFFB300),
      Color(0xFFEC407A),
      Color(0xFF29B6F6),
      Color(0xFFAB47BC),
    ];
    return [
      for (var i = 0; i < 10; i++)
        _confettiPiece(s, i, i == 3 ? color : palette[i % palette.length]),
    ];
  }

  static Widget _confettiPiece(double s, int i, Color color) {
    // Fixed layout (no randomness) so it looks the same every time.
    final angle =
        (i / 10) * 2 * math.pi - math.pi / 2 + (i.isEven ? 0.15 : -0.1);
    final r = s * (i.isEven ? 0.42 : 0.35);
    final dot = i % 3 == 0;
    return Transform.translate(
      offset: Offset(math.cos(angle) * r, math.sin(angle) * r),
      child: Transform.rotate(
        angle: angle + i,
        child: Container(
          width: s * (dot ? 0.042 : 0.06),
          height: s * (dot ? 0.042 : 0.024),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(s * 0.02),
          ),
        ),
      ),
    );
  }

  static List<Widget> _bars(double s, Color color) {
    const accents = [Color(0xFF26A69A), Color(0xFFFFB300), Color(0xFF29B6F6)];
    final barWidth = s * 0.07;
    return [
      Transform.translate(
        offset: Offset(s * 0.30, s * 0.22),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) SizedBox(width: s * 0.025),
              Container(
                width: barWidth,
                height: s * (0.10 + i * 0.07),
                decoration: BoxDecoration(
                  color: accents[i],
                  borderRadius: BorderRadius.circular(barWidth / 2),
                ),
              ),
            ],
          ],
        ),
      ),
      Transform.translate(
        offset: Offset(-s * 0.33, -s * 0.24),
        child: Container(
          width: s * 0.09,
          height: s * 0.09,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: math.max(1.5, s * 0.02)),
          ),
        ),
      ),
    ];
  }

  static List<Widget> _sparkles(double s, Color color) {
    const gold = Color(0xFFFFB300);
    final spots = [
      (Offset(-s * 0.34, -s * 0.24), 0.14, gold),
      (Offset(s * 0.35, -s * 0.30), 0.10, color),
      (Offset(s * 0.33, s * 0.26), 0.13, gold),
      (Offset(-s * 0.30, s * 0.30), 0.08, color),
    ];
    return [
      for (final (offset, f, c) in spots)
        Transform.translate(
          offset: offset,
          child: Icon(Icons.auto_awesome, size: s * f, color: c),
        ),
    ];
  }
}

/// A complete empty-state / call-to-action placeholder widget
/// combining an in-app graphic, title, subtitle, and primary/secondary action buttons.
class AppGraphicPlaceholder extends StatelessWidget {
  final CardNudgeGraphicType graphic;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final double graphicSize;

  const AppGraphicPlaceholder({
    super.key,
    required this.graphic,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.graphicSize = 170,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Animated graphic presentation
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.88, end: 1.0),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: AppGraphicWidget(
                type: graphic,
                width: graphicSize,
                height: graphicSize,
              ),
            ),
            const SizedBox(height: 24),

            // Title
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 10),

            // Subtitle
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),

            // Action Buttons
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(actionIcon ?? Icons.add_rounded, size: 20),
                label: Text(
                  actionLabel!,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],

            if (secondaryActionLabel != null && onSecondaryAction != null) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: onSecondaryAction,
                child: Text(secondaryActionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
