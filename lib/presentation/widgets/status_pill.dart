import 'package:card_nudge/presentation/theme/app_theme.dart';
import 'package:flutter/material.dart';

enum PillKind { overdue, soon, ok, nudge, info, neutral }

/// Small status label (24dp, radius 8) in the container colours of a status.
/// Always carries a word, so colour is never the only signal.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.kind = PillKind.neutral, this.icon});

  final String label;
  final PillKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.status;
    final (bg, fg) = switch (kind) {
      PillKind.overdue => (c.errorContainer, c.onErrorContainer),
      PillKind.soon => (s.warningContainer, s.onWarningContainer),
      PillKind.ok => (s.successContainer, s.onSuccessContainer),
      PillKind.nudge => (c.tertiaryContainer, c.onTertiaryContainer),
      PillKind.info => (c.primaryContainer, c.onPrimaryContainer),
      PillKind.neutral => (c.surfaceContainerHighest, c.onSurface),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: context.text.labelMedium?.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
