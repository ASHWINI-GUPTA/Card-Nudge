import 'package:flutter/material.dart';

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

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1), // Soft background
          borderRadius: BorderRadius.circular(16),
          border: Border(
            left: BorderSide(color: color, width: 4), // Accent line on the left
          ),
        ),
        // Transparent Material so ListTile ink splashes paint above the
        // tinted DecoratedBox instead of being hidden behind it.
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            onTap: onTap,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: color.withValues(alpha: 0.2),
              child: Icon(icon, color: color, size: 20),
            ),
            title: Text(
              text,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: onTap != null
                ? Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: color,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
