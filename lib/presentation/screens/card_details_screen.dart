import 'dart:math' as math;

import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:card_nudge/presentation/providers/format_provider.dart';
import 'package:card_nudge/presentation/providers/user_provider.dart';
import 'package:card_nudge/services/navigation_service.dart';
import 'package:flutter/material.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/bank_provider.dart';
import '../providers/credit_card_provider.dart';
import '../providers/payment_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/payment_due_entry_bottom_sheet.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/credit_card_face.dart';
import '../widgets/payment_history_bottom_sheet.dart';
import '../widgets/status_pill.dart';
import 'benefits_summary_screen.dart';
import 'card_card_form_screen.dart';
import 'emi_calculator_screen.dart';

class CardDetailsScreen extends ConsumerWidget {
  final CreditCardModel card;

  const CardDetailsScreen({super.key, required this.card});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final paymentsAsync = ref.watch(paymentProvider);
    final cardsAsync = ref.watch(creditCardProvider);
    final banks = ref.watch(bankProvider).valueOrNull ?? <BankModel>[];

    // Watch creditCardProvider so Billing & Due dates update reactively when payment is made
    final currentCard =
        cardsAsync.valueOrNull?.where((c) => c.id == card.id).firstOrNull ??
        card;
    final bank = banks.where((b) => b.id == currentCard.bankId).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Semantics(
          label: context.l10n.cardDetailsTitle,
          child: Text(
            bank?.name ?? currentCard.name,
            style: theme.textTheme.titleMedium,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              Icons.smart_toy_outlined,
              semanticLabel: context.l10n.cardBenefits,
              color: theme.colorScheme.onSurface,
            ),
            onPressed:
                () => NavigationService.navigateTo(
                  context,
                  BenefitsSummaryScreen(card: currentCard),
                ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: theme.colorScheme.onSurface),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            itemBuilder:
                (context) => [
                  PopupMenuItem(
                    value: 'emi',
                    child: Row(
                      children: [
                        Icon(
                          Icons.calculate_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        const Text('EMI Calculator'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: currentCard.isArchived ? 'unarchive' : 'archive',
                    child: Row(
                      children: [
                        Icon(
                          currentCard.isArchived
                              ? Icons.unarchive
                              : Icons.archive,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          currentCard.isArchived
                              ? context.l10n.buttonUnarchive
                              : context.l10n.archiveCard,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, color: theme.colorScheme.error),
                        const SizedBox(width: 12),
                        Text(
                          context.l10n.deleteCard,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                    ),
                  ),
                ],
            onSelected:
                (value) => _handleMenuAction(context, ref, value, currentCard),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: context.l10n.editCard,
        onPressed:
            () => _handleMenuAction(context, ref, 'edit', currentCard),
        child: const Icon(Icons.edit_outlined),
      ),
      body: paymentsAsync.when(
        data: (payments) {
          final upcoming =
              payments
                  .where((p) => p.cardId == currentCard.id && !p.isPaid)
                  .toList()
                ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
          final history =
              payments
                  .where((p) => p.cardId == currentCard.id && p.isPaid)
                  .toList();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(paymentProvider);
              ref.invalidate(creditCardProvider);
            },
            child: _DetailsBody(
              card: currentCard,
              bank: bank,
              upcoming: upcoming,
              history: history,
              onEditPayment:
                  (p) => NavigationService.showBottomSheet(
                    context: context,
                    builder:
                        (context) => PaymentDueEntryBottomSheet(
                          card: currentCard,
                          payment: p,
                        ),
                  ),
              onDeletePayment:
                  (p) => _showDeletePaymentConfirmation(context, ref, p),
            ),
          );
        },
        loading: () => const Center(child: CreditCardColorDotIndicator()),
        error:
            (error, stack) => Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Semantics(
                    label: context.l10n.paymentLoadError,
                    child: Text(
                      '${context.l10n.paymentLoadError}: $error',
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => ref.invalidate(paymentProvider),
                    child: Text(context.l10n.buttonRetry),
                  ),
                ],
              ),
            ),
      ),
    );
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    String value,
    CreditCardModel currentCard,
  ) async {
    final user = ref.watch(userProvider)!;

    switch (value) {
      case 'emi':
        NavigationService.navigateTo(
          context,
          EmiCalculatorScreen(initialCardId: currentCard.id),
        );
        break;
      case 'edit':
        NavigationService.navigateTo(
          context,
          CreditCardFormScreen(card: currentCard, user: user),
        );
        break;
      case 'delete':
        _showDeleteConfirmation(context, ref, currentCard);
        break;
      case 'archive':
        await ref.read(creditCardProvider.notifier).markArchive(currentCard.id);
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(content: Text(context.l10n.cardArchivedSuccess)),
        );
        NavigationService.pop(context);
        break;
      case 'unarchive':
        await ref
            .read(creditCardProvider.notifier)
            .markUnarchive(currentCard.id);
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(content: Text(context.l10n.cardUnarchivedSuccess)),
        );
        NavigationService.pop(context);
        break;
    }
  }

  void _showDeleteConfirmation(
    BuildContext context,
    WidgetRef ref,
    CreditCardModel currentCard,
  ) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Semantics(
              label: context.l10n.deleteCardConfirmation,
              child: Text(context.l10n.deleteCardConfirmation),
            ),
            content: Text(context.l10n.deleteCardMessage),
            actions: [
              TextButton(
                onPressed: () => NavigationService.pop(context),
                child: Semantics(
                  label: context.l10n.cancelButton,
                  child: Text(context.l10n.cancelButton),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () async {
                  try {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      AppSnackBar(
                        content: Text(context.l10n.cardDeletedSuccess),
                      ),
                    );
                    NavigationService.pop(context); // Close dialog
                    NavigationService.pop(context); // Return to CardListScreen
                    await ref
                        .read(creditCardProvider.notifier)
                        .delete(currentCard.id);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      AppSnackBar(
                        content: Text('${context.l10n.cardDeleteError}: $e'),
                      ),
                    );
                  }
                },
                child: Semantics(
                  label: context.l10n.deleteButton,
                  child: Text(context.l10n.deleteButton),
                ),
              ),
            ],
          ),
    );
  }

  void _showDeletePaymentConfirmation(
    BuildContext context,
    WidgetRef ref,
    PaymentModel payment,
  ) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Semantics(
              label: context.l10n.deletePaymentConfirmation,
              child: Text(context.l10n.deletePaymentConfirmation),
            ),
            content: Text(context.l10n.deletePaymentMessage),
            actions: [
              TextButton(
                onPressed: () => NavigationService.pop(context),
                child: Semantics(
                  label: context.l10n.cancelButton,
                  child: Text(context.l10n.cancelButton),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () async {
                  try {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      AppSnackBar(
                        content: Text(context.l10n.paymentDeletedSuccess),
                      ),
                    );
                    NavigationService.pop(context);
                    await ref.read(paymentProvider.notifier).delete(payment.id);

                    ref.invalidate(paymentProvider);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      AppSnackBar(
                        content: Text(
                          context.l10n.deletePaymentError(e.toString()),
                        ),
                      ),
                    );
                  }
                },
                child: Semantics(
                  label: context.l10n.deleteButton,
                  child: Text(context.l10n.deleteButton),
                ),
              ),
            ],
          ),
    );
  }
}

class _DetailsBody extends ConsumerWidget {
  const _DetailsBody({
    required this.card,
    required this.bank,
    required this.upcoming,
    required this.history,
    required this.onEditPayment,
    required this.onDeletePayment,
  });

  final CreditCardModel card;
  final BankModel? bank;
  final List<PaymentModel> upcoming;
  final List<PaymentModel> history;
  final void Function(PaymentModel) onEditPayment;
  final void Function(PaymentModel) onDeletePayment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final fmt = ref.watch(formatHelperProvider);
    final next = upcoming.firstOrNull;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int? days;
    var urgency = DueUrgency.none;
    var kind = PillKind.neutral;
    var label = '';
    if (next != null) {
      final due = DateTime(
        next.dueDate.year,
        next.dueDate.month,
        next.dueDate.day,
      );
      days = due.differenceInDaysCeil(today);
      if (days < 0) {
        label = 'Overdue ${-days}d';
        urgency = DueUrgency.overdue;
        kind = PillKind.overdue;
      } else if (days == 0) {
        label = context.l10n.dueToday;
        urgency = DueUrgency.soon;
        kind = PillKind.soon;
      } else {
        label = '$days days';
        urgency = days <= 7 ? DueUrgency.soon : DueUrgency.ok;
        kind = days <= 7 ? PillKind.soon : PillKind.ok;
      }
    }

    final owed = upcoming.fold<double>(0, (s, p) => s + p.dueAmount);
    final limit = card.creditLimit;
    final util = limit > 0 ? (owed / limit).clamp(0.0, 1.0) : 0.0;
    final utilColor =
        util > 0.5
            ? c.error
            : (util > 0.3 ? context.status.warning : context.status.success);
    final available = (limit - owed).clamp(0.0, double.infinity);

    final start = card.billingDate;
    final end = card.dueDate;
    final span = end.difference(start).inHours;
    final cycle =
        span <= 0
            ? 0.0
            : (now.difference(start).inHours / span).clamp(0.0, 1.0);

    Widget tile({required Widget child}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: child,
    );

    final sorted = [...history]..sort((a, b) {
      final da = a.paymentDate ?? a.dueDate;
      final db = b.paymentDate ?? b.dueDate;
      return db.compareTo(da);
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        LayoutBuilder(
          builder: (context, box) => Center(
            child: SizedBox(
              width: CreditCardFace.maxWidth,
              child: _TiltCard(
                child: CreditCardFace(
                  card: card,
                  bank: bank,
                  height: CreditCardFace.heightFor(box.maxWidth),
                  pillLabel: days == null ? null : label,
                  urgency: urgency,
                  autoDebit: card.isAutoDebitEnabled,
                  billing: CardBilling(
                    statement: DateFormat('d MMM').format(start),
                    due: DateFormat('d MMM').format(end),
                    amount: next == null
                        ? null
                        : fmt.formatCurrency(next.dueAmount, decimalDigits: 0),
                    cycle: (days != null && days < 0) ? 1.0 : cycle,
                    state: cycleStateOf(
                      statement: start,
                      payments: [...upcoming, ...history],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                next == null
                    ? 'Next payment'
                    : 'Next payment · ${DateFormat('d MMM').format(next.dueDate)}',
                style: t.labelLarge?.copyWith(color: c.onSurfaceVariant),
              ),
            ),
            if (next != null) StatusPill(label, kind: kind),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  next == null
                      ? 'Nothing due'
                      : fmt.formatCurrency(next.dueAmount, decimalDigits: 0),
                  style: t.displaySmall,
                ),
              ),
            ),
            if (next != null) ...[
              IconButton(
                tooltip: context.l10n.editCard,
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => onEditPayment(next),
              ),
              IconButton(
                tooltip: context.l10n.deleteCard,
                icon: Icon(Icons.delete_outline, color: c.error),
                onPressed: () => onDeletePayment(next),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed:
                () => NavigationService.showBottomSheet(
                  context: context,
                  builder:
                      (_) =>
                          next != null
                              ? PaymentHistoryBottomSheet(
                                payment: next,
                                card: card,
                                isAutoDebit: card.isAutoDebitEnabled,
                              )
                              : PaymentDueEntryBottomSheet(card: card),
                ),
            icon: Icon(
              next != null ? Icons.check_rounded : Icons.add,
              size: 18,
            ),
            label: Text(
              next != null
                  ? context.l10n.logPaymentButton
                  : context.l10n.addDueButton,
            ),
          ),
        ),
        const SizedBox(height: 16),
        tile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Billing cycle', style: t.titleSmall)),
                  Text(
                    '${DateFormat('d MMM').format(start)} → ${DateFormat('d MMM').format(end)}',
                    style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Statement',
                    style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                  Text(
                    'Due ${DateFormat('d MMM').format(end)}',
                    style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              IgnorePointer(
                child: Slider(
                  value: cycle,
                  onChanged: (_) {},
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: tile(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Credit limit',
                        style: t.labelMedium?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          fmt.formatCurrency(limit, decimalDigits: 0),
                          style: t.titleLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: tile(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Available',
                        style: t.labelMedium?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          fmt.formatCurrency(available, decimalDigits: 0),
                          style: t.titleLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        tile(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Utilization · ${(util * 100).round()}%',
                style: t.labelMedium?.copyWith(color: c.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: util,
                minHeight: 8,
                color: utilColor,
                backgroundColor: c.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(context.l10n.paymentHistory, style: t.titleMedium),
        const SizedBox(height: 8),
        if (sorted.isEmpty)
          tile(
            child: Row(
              children: [
                Icon(Icons.payments_outlined, color: c.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(context.l10n.noPastPayments, style: t.bodyMedium),
                ),
              ],
            ),
          )
        else
          for (final p in sorted)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceContainer,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fmt.formatCurrency(p.paidAmount, decimalDigits: 0),
                            style: t.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Paid ${DateFormat('d MMM yyyy').format(p.paymentDate ?? p.dueDate)} · due ${DateFormat('d MMM').format(p.dueDate)}',
                            style: t.bodySmall?.copyWith(
                              color: c.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(
                      p.isDelayed ? 'Late' : 'On time',
                      kind: p.isDelayed ? PillKind.overdue : PillKind.ok,
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// Card that tilts in 3D to follow the finger, easing back on release.
class _TiltCard extends StatefulWidget {
  const _TiltCard({required this.child});
  final Widget child;

  @override
  State<_TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<_TiltCard> {
  Offset _tilt = Offset.zero; // -1..1 on each axis
  bool _active = false;

  void _update(Offset local, Size size) {
    setState(() {
      _active = true;
      _tilt = Offset(
        ((local.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
        ((local.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _reset() => setState(() {
    _active = false;
    _tilt = Offset.zero;
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, 200);
        return GestureDetector(
          onPanStart: (d) => _update(d.localPosition, size),
          onPanUpdate: (d) => _update(d.localPosition, size),
          onPanEnd: (_) => _reset(),
          onPanCancel: _reset,
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(end: _tilt),
            duration:
                _active
                    ? const Duration(milliseconds: 90)
                    : const Duration(milliseconds: 500),
            curve: _active ? Curves.linear : AppMotion.standard,
            builder: (context, v, child) {
              const max = 14 * math.pi / 180;
              return Transform(
                alignment: Alignment.center,
                transform:
                    Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateY(v.dx * max)
                      ..rotateX(-v.dy * max),
                child: child,
              );
            },
            child: widget.child,
          ),
        );
      },
    );
  }
}
