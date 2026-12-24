import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../services/navigation_service.dart';
import '../providers/bank_provider.dart';
import '../providers/format_provider.dart';
import '../screens/card_details_screen.dart';
import '../theme/app_theme.dart';
import 'credit_card_face.dart';
import 'payment_due_entry_bottom_sheet.dart';
import 'payment_history_bottom_sheet.dart';
import 'status_pill.dart';

/// true = compact list (the default), false = card carousel. Toggled from the
/// Wallet header; the Dashboard's wallet shortcuts switch it to the carousel.
final walletListModeProvider = StateProvider<bool>((ref) => true);

/// Wallet: one card at a time in a snapping carousel (neighbours shrink and
/// fade), a colour scrubber, and a tinted detail panel for the selected card.
/// Spec: docs/redesign (screen 03).
class WalletCarousel extends ConsumerStatefulWidget {
  const WalletCarousel({
    super.key,
    required this.cards,
    required this.unpaid,
    required this.payments,
    required this.balanceOf,
    required this.statementDateOf,
  });

  final List<CreditCardModel> cards;
  final List<PaymentModel> unpaid;

  /// Every payment (paid and unpaid) — used to tell which state a cycle is in.
  final List<PaymentModel> payments;
  final double Function(CreditCardModel) balanceOf;
  final DateTime Function(CreditCardModel) statementDateOf;

  @override
  ConsumerState<WalletCarousel> createState() => _WalletCarouselState();
}

class _WalletCarouselState extends ConsumerState<WalletCarousel> {
  PageController _controller = PageController(viewportFraction: 0.92);
  double _page = 0;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onPage);
  }

  void _onPage() {
    final p = _controller.page ?? 0;
    final i = p.round().clamp(0, widget.cards.length - 1);
    if (p != _page || i != _index) {
      setState(() {
        _page = p;
        _index = i;
      });
    }
  }

  /// The PageView is thrown away while the List view is showing, so its
  /// controller loses its position. Build a fresh one at the selected card,
  /// otherwise the carousel keeps scale/fade values from the old position and
  /// draws half-faded, mis-sized cards.
  void _resetCarousel() {
    _controller.removeListener(_onPage);
    _controller.dispose();
    final start = _index.clamp(0, widget.cards.length - 1);
    _page = start.toDouble();
    _controller = PageController(
      viewportFraction: 0.92,
      initialPage: start,
    )..addListener(_onPage);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  ({String label, DueUrgency urgency, PillKind kind, int? days}) _status(
    PaymentModel? p,
  ) {
    if (p == null) {
      return (label: '', urgency: DueUrgency.none, kind: PillKind.neutral, days: null);
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(p.dueDate.year, p.dueDate.month, p.dueDate.day)
        .differenceInDaysCeil(today);
    if (d < 0) {
      return (label: 'Overdue ${-d}d', urgency: DueUrgency.overdue, kind: PillKind.overdue, days: d);
    }
    if (d == 0) {
      return (label: context.l10n.dueToday, urgency: DueUrgency.soon, kind: PillKind.soon, days: d);
    }
    return (
      label: '$d days',
      urgency: d <= 7 ? DueUrgency.soon : DueUrgency.ok,
      kind: d <= 7 ? PillKind.soon : PillKind.ok,
      days: d,
    );
  }

  PaymentModel? _nextOf(CreditCardModel c) {
    final list = widget.unpaid.where((p) => p.cardId == c.id).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return list.firstOrNull;
  }

  CardBilling _billingOf(CreditCardModel card, String Function(double) money) {
    final p = _nextOf(card);
    // Same dates the card details screen shows: the card's current cycle.
    final start = card.billingDate;
    final end = card.dueDate;
    final span = end.difference(start).inHours;
    final cycle = span <= 0
        ? 0.0
        : (DateTime.now().difference(start).inHours / span).clamp(0.0, 1.0);
    final overdue = p != null && _status(p).days! < 0;
    return CardBilling(
      statement: DateFormat('d MMM').format(start),
      due: DateFormat('d MMM').format(end),
      amount: p == null ? null : money(p.dueAmount),
      cycle: overdue ? 1.0 : cycle,
      state: cycleStateOf(
        statement: start,
        payments: widget.payments.where((x) => x.cardId == card.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    final banks = ref.watch(bankProvider).valueOrNull ?? <BankModel>[];
    final fmt = ref.watch(formatHelperProvider);
    String money(double v) => fmt.formatCurrency(v, decimalDigits: 0);
    BankModel? bankOf(CreditCardModel x) =>
        banks.where((b) => b.id == x.bankId).firstOrNull;
    final listMode = ref.watch(walletListModeProvider);
    ref.listen<bool>(walletListModeProvider, (prev, next) {
      if (prev == true && next == false) _resetCarousel();
    });
    final sel = cards[_index.clamp(0, cards.length - 1)];
    final selBank = bankColorOf(bankOf(sel));

    final width = MediaQuery.sizeOf(context).width;
    const fraction = 0.92;
    // A real card is ~1.586:1, so height follows the width.
    final faceH = CreditCardFace.heightFor(width * fraction - 12);

    var overdueN = 0, weekN = 0;
    for (final card in cards) {
      final d = _status(_nextOf(card)).days;
      if (d == null) continue;
      if (d < 0) {
        overdueN++;
      } else if (d <= 7) {
        weekN++;
      }
    }

    final summary = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          if (overdueN > 0) ...[
            StatusPill('$overdueN overdue', kind: PillKind.overdue),
            const SizedBox(width: 8),
          ],
          if (weekN > 0) ...[
            StatusPill('$weekN due this week', kind: PillKind.soon),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );

    if (listMode) {
      return ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          summary,
          _ListTotals(
            count: cards.length,
            due: cards.fold<double>(0, (s, x) => s + (_nextOf(x)?.dueAmount ?? 0)),
            used: cards.fold<double>(0, (s, x) => s + widget.balanceOf(x)),
            limit: cards.fold<double>(0, (s, x) => s + x.creditLimit),
            money: money,
            compact: (v) => fmt.formatCurrencyCompact(v),
          ),
          for (final card in ([...cards]..sort((a, b) {
            int rank(CreditCardModel x) {
              final d = _status(_nextOf(x)).days;
              return d ?? 100000;
            }
            return rank(a).compareTo(rank(b));
          })))
            _ListRow(
              card: card,
              bank: bankOf(card),
              status: _status(_nextOf(card)),
              billing: _billingOf(card, money),
              util: () {
                final l = card.creditLimit;
                return l > 0 ? (widget.balanceOf(card) / l).clamp(0.0, 1.0) : 0.0;
              }(),
              onTap: () => NavigationService.navigateTo(
                context,
                CardDetailsScreen(card: card),
              ),
            ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        summary,
        SizedBox(
          height: faceH + 4,
          child: PageView.builder(
            controller: _controller,
            clipBehavior: Clip.none,
            itemCount: cards.length,
            itemBuilder: (context, i) {
              final dist = (i - _page).abs().clamp(0.0, 1.0);
              final scale = 1 - 0.12 * dist;
              final opacity = 1 - 0.55 * dist;
              final card = cards[i];
              final st = _status(_nextOf(card));
              return Align(
                alignment: Alignment.topCenter,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: CreditCardFace.maxWidth,
                        ),
                        child: CreditCardFace(
                          card: card,
                          bank: bankOf(card),
                          height: faceH,
                          pillLabel: st.days == null ? null : st.label,
                          urgency: st.urgency,
                          autoDebit: card.isAutoDebitEnabled,
                          billing: _billingOf(card, money),
                          onTap: () {
                            if (i == _index) {
                              NavigationService.navigateTo(
                                context,
                                CardDetailsScreen(card: card),
                              );
                            } else {
                              _controller.animateToPage(
                                i,
                                duration: const Duration(milliseconds: 350),
                                curve: AppMotion.standard,
                              );
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        _Scrubber(
          colors: [for (final x in cards) bankColorOf(bankOf(x))],
          index: _index,
          onTap: (i) => _controller.animateToPage(
            i,
            duration: const Duration(milliseconds: 350),
            curve: AppMotion.standard,
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _DetailPanel(
              key: ValueKey(sel.id),
              card: sel,
              tint: selBank,
              payment: _nextOf(sel),
              status: _status(_nextOf(sel)),
              balance: widget.balanceOf(sel),
              statementDate: widget.statementDateOf(sel),
            ),
          ),
        ),
      ],
    );
  }
}

class _Scrubber extends StatelessWidget {
  const _Scrubber({
    required this.colors,
    required this.index,
    required this.onTap,
  });
  final List<Color> colors;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < colors.length; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: i == index ? 38 : 18,
                height: 6,
                decoration: BoxDecoration(
                  color: colors[i].withValues(alpha: i == index ? 1 : 0.35),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Due across the cards in view, utilisation and available credit.
class _ListTotals extends StatelessWidget {
  const _ListTotals({
    required this.count,
    required this.due,
    required this.used,
    required this.limit,
    required this.money,
    required this.compact,
  });
  final int count;
  final double due, used, limit;
  final String Function(double) money;
  final String Function(double) compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    Widget cell(String label, String value, int flex) => Expanded(
      flex: flex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.labelSmall?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(value, style: t.titleMedium),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          children: [
            cell('Due across $count card${count == 1 ? '' : 's'}', money(due), 135),
            const SizedBox(width: 8),
            cell('Utilization', '${limit > 0 ? (used / limit * 100).round() : 0}%', 100),
            const SizedBox(width: 8),
            cell('Available', compact((limit - used).clamp(0, double.infinity)), 100),
          ],
        ),
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.card,
    required this.bank,
    required this.status,
    required this.billing,
    required this.util,
    required this.onTap,
  });
  final CreditCardModel card;
  final BankModel? bank;
  final ({String label, DueUrgency urgency, PillKind kind, int? days}) status;
  final CardBilling billing;
  final double util;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final bar = cycleStateSurfaceColor(context, billing.state);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: status.urgency == DueUrgency.overdue
            ? Color.alphaBlend(c.error.withValues(alpha: 0.10), c.surfaceContainer)
            : c.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: Row(
              children: [
                BankLogo(bank: bank, size: 44, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    card.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.titleSmall,
                                  ),
                                ),
                                if (card.isFavorite) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFB224)),
                                ],
                                if (card.isAutoDebitEnabled) ...[
                                  const SizedBox(width: 4),
                                  Icon(Icons.autorenew_rounded, size: 14, color: c.onSurfaceVariant),
                                ],
                              ],
                            ),
                          ),
                          Text(billing.amount ?? 'Nothing due', style: t.titleSmall),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                                children: [
                                  TextSpan(text: '${bank?.name ?? ''} ••${card.last4Digits} · '),
                                  TextSpan(
                                    text: '${(util * 100).round()}% used',
                                    style: TextStyle(
                                      color: util > 0.7
                                          ? c.error
                                          : util > 0.3
                                          ? context.status.warning
                                          : context.status.success,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (status.days != null)
                            StatusPill(status.label, kind: status.kind),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: billing.cycle,
                        minHeight: 4,
                        color: bar,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor: c.surfaceContainerHighest,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Bill ${billing.statement}',
                            style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(color: bar, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                cycleStateLabel(billing.state),
                                style: t.labelSmall?.copyWith(color: bar, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          Text(
                            'Due ${billing.due}',
                            style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailPanel extends ConsumerWidget {
  const _DetailPanel({
    super.key,
    required this.card,
    required this.tint,
    required this.payment,
    required this.status,
    required this.balance,
    required this.statementDate,
  });

  final CreditCardModel card;
  final Color tint;
  final PaymentModel? payment;
  final ({String label, DueUrgency urgency, PillKind kind, int? days}) status;
  final double balance;
  final DateTime statementDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final fmt = ref.watch(formatHelperProvider);
    final limit = card.creditLimit;
    final util = limit > 0 ? (balance / limit).clamp(0.0, 1.0) : 0.0;
    final pct = (util * 100).round();
    final high = util > 0.3;
    final utilColor = util > 0.5
        ? c.error
        : (high ? context.status.warning : context.status.success);
    final available = (limit - balance).clamp(0.0, double.infinity);

    Widget tile(Widget child) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: child,
        );

    void logPayment() {
      if (payment != null) {
        NavigationService.showBottomSheet(
          context: context,
          builder: (_) => PaymentHistoryBottomSheet(
            payment: payment!,
            card: card,
            isAutoDebit: card.isAutoDebitEnabled,
          ),
        );
      } else {
        NavigationService.showBottomSheet(
          context: context,
          builder: (_) => PaymentDueEntryBottomSheet(card: card),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: const Alignment(0.4, 1),
              colors: [
                Color.alphaBlend(tint.withValues(alpha: 0.24), c.surfaceContainer),
                c.surfaceContainer,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      payment == null
                          ? 'Next payment'
                          : 'Next payment · ${DateFormat('d MMM').format(payment!.dueDate)}',
                      style: t.labelLarge?.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                  if (payment != null) StatusPill(status.label, kind: status.kind),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  payment == null
                      ? 'Nothing due'
                      : fmt.formatCurrency(payment!.dueAmount, decimalDigits: 0),
                  style: t.displaySmall,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: logPayment,
                  icon: Icon(
                    payment != null ? Icons.check_rounded : Icons.add,
                    size: 18,
                  ),
                  label: Text(
                    payment != null
                        ? context.l10n.logPaymentButton
                        : context.l10n.addDueButton,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.utilization,
                        style: t.labelLarge?.copyWith(color: c.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          SizedBox(
                            width: 64,
                            height: 64,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CircularProgressIndicator(
                                  value: util,
                                  strokeWidth: 8,
                                  strokeCap: StrokeCap.round,
                                  color: utilColor,
                                  backgroundColor: c.surfaceContainerHighest,
                                ),
                                Center(child: Text('$pct%', style: t.titleSmall)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              util > 0.5
                                  ? 'Too high — pay down'
                                  : high
                                      ? 'A little high'
                                      : 'Healthy',
                              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: tile(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Available',
                        style: t.labelLarge?.copyWith(color: c.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          fmt.formatCurrency(available, decimalDigits: 0),
                          style: t.headlineSmall,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'of ${fmt.formatCurrency(limit, decimalDigits: 0)}',
                        style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
