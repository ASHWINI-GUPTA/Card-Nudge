import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
  String get assetPath {
    switch (this) {
      case CardNudgeGraphicType.logo:
        return 'assets/icons/card_nudge.png';
      case CardNudgeGraphicType.emptyCards:
        return 'assets/graphics/cards_empty_state.png';
      case CardNudgeGraphicType.duesPaidCelebration:
        return 'assets/graphics/dues_paid_celebration.png';
      case CardNudgeGraphicType.spendAnalytics:
        return 'assets/graphics/spend_analytics_hero.png';
      case CardNudgeGraphicType.dueDateNudge:
        return 'assets/graphics/due_date_nudge.png';
      case CardNudgeGraphicType.cardPerks:
        return 'assets/graphics/card_perks_benefits.png';
      case CardNudgeGraphicType.archivedCards:
        return 'assets/graphics/archived_cards_vector.svg';
    }
  }

  bool get isSvg => assetPath.endsWith('.svg');
}

/// A standalone widget that renders any Card Nudge in-app graphic
/// with smooth subtle ambient glow and rounded corners.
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Widget imageContent;
    if (type.isSvg) {
      imageContent = SvgPicture.asset(
        type.assetPath,
        width: width,
        height: height,
        fit: fit,
      );
    } else {
      imageContent = ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.asset(
          type.assetPath,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (context, error, stackTrace) => Icon(
            Icons.credit_card_rounded,
            size: width ?? 64,
            color: theme.colorScheme.primary,
          ),
        ),
      );
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: withShadow
            ? [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.45)
                      : theme.colorScheme.primary.withValues(alpha: 0.12),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: imageContent,
    );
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
