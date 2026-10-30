import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/hive/models/credit_card_model.dart';
import '../../helper/app_localizations_extension.dart';
import '../../providers/credit_card_summary_provider.dart';
import '../widgets/benefits_feedback_bar.dart';

class BenefitsSummaryScreen extends ConsumerWidget {
  final CreditCardModel card;

  const BenefitsSummaryScreen({super.key, required this.card});

  void _shareSummary(BuildContext context, String markdownSummary) {
    Clipboard.setData(
      ClipboardData(text: '${card.name} Benefits:\n\n$markdownSummary'),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaries = ref.watch(creditCardSummariesProvider);
    final summaryNotifier = ref.read(creditCardSummariesProvider.notifier);
    final summary =
        summaries.where((s) => s.cardId == card.id).firstOrNull ??
        summaryNotifier.getSummaryByCardId(card.id);

    final theme = Theme.of(context);
    final hasSummary =
        summary != null && summary.markdownSummary.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text('${card.name} ${context.l10n.cardBenefits}'),
        centerTitle: false,
        actions: [
          if (hasSummary)
            IconButton(
              tooltip: context.l10n.share,
              icon: const Icon(Icons.share_outlined),
              onPressed: () => _shareSummary(context, summary.markdownSummary),
            ),
        ],
      ),
      body: SafeArea(
        child:
            hasSummary
                ? SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Card & AI Metadata Header
                      _buildHeader(context, theme, summary),
                      const SizedBox(height: 20),

                      // Markdown Content
                      _buildMarkdownContent(
                        context,
                        theme,
                        summary.markdownSummary,
                      ),
                      const SizedBox(height: 28),

                      // Feedback Bar
                      BenefitsFeedbackBar(
                        cardId: card.id,
                        cardName: card.name,
                        markdownSummary: summary.markdownSummary,
                        userLiked: summary.userLiked,
                        userDisliked: summary.userDisliked,
                        onLike: () {
                          summaryNotifier.toggleLike(card.id);
                        },
                        onDislike: () {
                          summaryNotifier.toggleDislike(card.id);
                        },
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                )
                : _buildEmptyState(context, theme),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ThemeData theme, dynamic summary) {
    final colorScheme = theme.colorScheme;
    final formattedDate = DateFormat.yMMMd().format(
      summary.updatedAt.toLocal(),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.aiGeneratedSummary,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '•••• ${card.last4Digits}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.schedule,
                size: 14,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                context.l10n.lastUpdated(formattedDate),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMarkdownContent(
    BuildContext context,
    ThemeData theme,
    String markdownSummary,
  ) {
    final colorScheme = theme.colorScheme;

    final markdownStyleSheet = MarkdownStyleSheet(
      // Headings
      h1: theme.textTheme.titleLarge?.copyWith(
        color: colorScheme.primary,
        fontWeight: FontWeight.bold,
        letterSpacing: -0.3,
      ),
      h1Padding: const EdgeInsets.only(top: 20, bottom: 8),
      h2: theme.textTheme.titleMedium?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w700,
      ),
      h2Padding: const EdgeInsets.only(top: 16, bottom: 6),
      h3: theme.textTheme.titleSmall?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      h3Padding: const EdgeInsets.only(top: 12, bottom: 4),

      // Paragraphs & Body
      p: theme.textTheme.bodyMedium?.copyWith(
        height: 1.6,
        color: colorScheme.onSurface.withValues(alpha: 0.88),
      ),
      pPadding: const EdgeInsets.only(bottom: 8),

      // Lists
      listBullet: theme.textTheme.bodyMedium?.copyWith(
        color: colorScheme.primary,
        fontWeight: FontWeight.bold,
      ),
      listBulletPadding: const EdgeInsets.only(right: 6),
      listIndent: 22.0,

      // Spacing & Block separation
      blockSpacing: 12.0,

      // Blockquotes
      blockquote: theme.textTheme.bodyMedium?.copyWith(
        fontStyle: FontStyle.italic,
        color: colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
      blockquoteDecoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(color: colorScheme.primary, width: 3.5),
        ),
      ),
      blockquotePadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 10,
      ),

      // Code blocks
      code: theme.textTheme.bodySmall?.copyWith(
        fontFamily: 'monospace',
        color: colorScheme.primary,
        backgroundColor: colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.6,
        ),
      ),
      codeblockDecoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      codeblockPadding: const EdgeInsets.all(12),

      // Dividers
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
      ),

      // Links
      a: TextStyle(
        color: colorScheme.primary,
        decoration: TextDecoration.underline,
        fontWeight: FontWeight.w500,
      ),

      // Tables
      tableBorder: TableBorder.all(
        color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        width: 1,
        borderRadius: BorderRadius.circular(8),
      ),
      tableHead: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: colorScheme.onSurface,
      ),
      tableBody: theme.textTheme.bodyMedium?.copyWith(
        color: colorScheme.onSurface.withValues(alpha: 0.88),
      ),
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: MarkdownBody(
        data: markdownSummary,
        selectable: true,
        styleSheet: markdownStyleSheet,
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome_outlined,
                size: 48,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              context.l10n.noBenefitsSummaryAvailable,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.benefitsEmptyStateSecondary,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
