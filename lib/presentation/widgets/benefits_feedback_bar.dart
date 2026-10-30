import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../helper/app_localizations_extension.dart';

class BenefitsFeedbackBar extends StatelessWidget {
  final String cardId;
  final String cardName;
  final String markdownSummary;
  final bool userLiked;
  final bool userDisliked;
  final VoidCallback onLike;
  final VoidCallback onDislike;

  const BenefitsFeedbackBar({
    super.key,
    required this.cardId,
    required this.cardName,
    required this.markdownSummary,
    required this.userLiked,
    required this.userDisliked,
    required this.onLike,
    required this.onDislike,
  });

  Future<void> _shareSummary(BuildContext context) async {
    await Clipboard.setData(
      ClipboardData(text: '$cardName Benefits:\n\n$markdownSummary'),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(context.l10n.benefitsCopied)),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _sendDetailedFeedback(BuildContext context) async {
    final Uri emailLaunchUri = Uri(
      scheme: 'mailto',
      path: 'ashwini@fnlsg.in',
      queryParameters: {
        'subject': 'Feedback: $cardName Benefits',
        'body':
            'Hi, I would like to share feedback regarding the benefits summary for $cardName:\n\n',
      },
    );

    try {
      if (await canLaunchUrl(emailLaunchUri)) {
        await launchUrl(emailLaunchUri);
      } else {
        if (!context.mounted) return;
        _showFeedbackDialog(context);
      }
    } catch (_) {
      if (!context.mounted) return;
      _showFeedbackDialog(context);
    }
  }

  void _showFeedbackDialog(BuildContext context) {
    final textController = TextEditingController();
    final theme = Theme.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.shareFeedback),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.shareFeedbackSubtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: textController,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'ashwini@fnlsg.in',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.buttonClose),
          ),
          FilledButton(
            onPressed: () async {
              final content = textController.text.trim();
              if (content.isNotEmpty) {
                final Uri emailUri = Uri(
                  scheme: 'mailto',
                  path: 'ashwini@fnlsg.in',
                  queryParameters: {
                    'subject': 'Feedback: $cardName Benefits',
                    'body': content,
                  },
                );
                await launchUrl(emailUri);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(context.l10n.buttonSave),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                context.l10n.wasThisHelpful,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              // Thumbs Up
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    onLike();
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(context.l10n.thanksFeedback),
                        duration: const Duration(seconds: 1),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: userLiked
                          ? colorScheme.primaryContainer
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      userLiked
                          ? Icons.thumb_up_rounded
                          : Icons.thumb_up_outlined,
                      size: 20,
                      color: userLiked
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Thumbs Down
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    onDislike();
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(context.l10n.thanksFeedback),
                        duration: const Duration(seconds: 1),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: userDisliked
                          ? colorScheme.errorContainer
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      userDisliked
                          ? Icons.thumb_down_rounded
                          : Icons.thumb_down_outlined,
                      size: 20,
                      color: userDisliked
                          ? colorScheme.onErrorContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Share Feedback button (mailto / suggestion)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _sendDetailedFeedback(context),
                  icon: const Icon(Icons.rate_review_outlined, size: 18),
                  label: Text(
                    context.l10n.shareFeedback,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Share Summary (copy / share)
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _shareSummary(context),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(
                    context.l10n.share,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
