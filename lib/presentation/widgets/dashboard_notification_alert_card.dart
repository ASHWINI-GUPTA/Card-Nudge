import 'package:flutter/material.dart';

/// A nudge: tonal container tinted with the alert [color], icon, one line of
/// text and an optional chevron. No border, no accent stripe (M3).
class DashboardNotificationAlertCard extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const DashboardNotificationAlertCard({
    super.key,
    required this.text,
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: Color.alphaBlend(color.withValues(alpha: 0.14), cs.surfaceContainerLow),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          leading: Icon(icon, color: color, size: 24),
          title: Text(text, style: theme.textTheme.bodyMedium),
          trailing: onTap != null
              ? Icon(Icons.chevron_right, color: cs.onSurfaceVariant)
              : null,
        ),
      ),
    );
  }
}
