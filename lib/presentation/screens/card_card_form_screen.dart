import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/helper/date_extension.dart';
import 'package:flutter/material.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/svg.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../constants/popular_cards.dart';
import '../../data/enums/card_type.dart';
import '../../data/hive/models/bank_model.dart';
import '../../data/hive/models/credit_card_model.dart';
import '../../data/hive/models/user_model.dart';
import '../../services/navigation_service.dart';
import '../providers/credit_card_provider.dart';
import '../providers/bank_provider.dart';
import '../widgets/credit_card_color_dot_indicator.dart';
import '../widgets/credit_card_face.dart';

class CreditCardFormScreen extends ConsumerStatefulWidget {
  final CreditCardModel? card;
  final UserModel user;

  const CreditCardFormScreen({super.key, required this.user, this.card});

  @override
  ConsumerState<CreditCardFormScreen> createState() =>
      _CreditCardFormScreenState();
}

class _CreditCardFormScreenState extends ConsumerState<CreditCardFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _cardNameController;
  late final TextEditingController _bankNameController;
  final _cardNameFocus = FocusNode();
  late final TextEditingController _cardTypeController;
  late final TextEditingController _last4DigitsController;
  late final TextEditingController _limitController;
  DateTime? _billingDate;
  bool _isSubmitting = false;
  Map<String, String>? _selectedCardType;
  Map<String, String>? _selectedBank;
  bool _isAutoDebitEnabled = false;
  int _dueGracePeriodDays = 20;
  final TextEditingController _gracePeriodController = TextEditingController(
    text: '20',
  );

  @override
  void initState() {
    super.initState();
    final card = widget.card;
    _cardNameController = TextEditingController(text: card?.name ?? '');
    _bankNameController = TextEditingController(text: card?.bankId ?? '');
    _cardTypeController = TextEditingController(
      text: card?.cardType.name ?? '',
    );
    _last4DigitsController = TextEditingController(
      text: card?.last4Digits ?? '',
    );
    _limitController = TextEditingController(
      text: card?.creditLimit.toString() ?? '',
    );
    _billingDate = card?.billingDate;
    _isAutoDebitEnabled = card?.isAutoDebitEnabled ?? false;
    _dueGracePeriodDays = card?.dueGracePeriodDays ?? 20;
    _gracePeriodController.text = _dueGracePeriodDays.toString();
    if (card == null) {
      _selectedCardType = {
        'id': CardType.Visa.name,
        'label': CardType.Visa.name,
        'iconPath': CardType.Visa.logoPath,
      };
      _cardTypeController.text = CardType.Visa.name;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.card != null) {
        final banksAsync = ref.read(bankProvider);
        if (banksAsync.hasValue && banksAsync.value!.isNotEmpty) {
          final bank = banksAsync.value!.firstWhere(
            (b) => b.id == widget.card!.bankId,
          );
          setState(() {
            _selectedBank = {
              'id': bank.id,
              'label': bank.name,
              'iconPath': bank.logoPath ?? '',
            };
            _bankNameController.text = bank.name;
          });
        }
        final cardType = CardType.values.firstWhere(
          (type) => type.name == widget.card!.cardType.name,
          orElse: () => CardType.Visa,
        );
        setState(() {
          _selectedCardType = {
            'id': cardType.name,
            'label': cardType.name,
            'iconPath': cardType.logoPath,
          };
          _cardTypeController.text = cardType.name;
        });
      }
    });
  }

  Future<CreditCardModel?> _saveCard(BuildContext context) async {
    print('[DEBUG] AddCardScreen._saveCard called');
    if (_formKey.currentState?.validate() != true || _billingDate == null) {
      if (_billingDate == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(content: Text(context.l10n.selectDatesError)),
        );
      }
      return null;
    }

    setState(() => _isSubmitting = true);

    try {
      final cardType = CardType.values.firstWhere(
        (type) => type.name == _cardTypeController.text.trim(),
        orElse: () => CardType.Visa,
      );

      final updatedCard = CreditCardModel(
        id: widget.card?.id,
        userId: widget.user.id,
        name: _cardNameController.text.trim(),
        bankId: _selectedBank?['id'],
        last4Digits: _last4DigitsController.text.trim(),
        billingDate: _billingDate!,
        dueDate: _billingDate!.dueDateFromBillingGrace(_dueGracePeriodDays),
        creditLimit: double.parse(_limitController.text.trim()),
        currentUtilization: widget.card?.currentUtilization ?? 0.0,
        cardType: cardType,
        isAutoDebitEnabled: _isAutoDebitEnabled,
        dueGracePeriodDays: _dueGracePeriodDays,
      );

      print('[DEBUG] Calling creditCardProvider.save');
      await ref.read(creditCardProvider.notifier).save(updatedCard);

      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text(
            widget.card == null
                ? context.l10n.cardAddedSuccess
                : context.l10n.cardUpdatedSuccess,
          ),
        ),
      );
      return updatedCard;
    } catch (e) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('${context.l10n.cardSaveError}: $e')),
      );
      return null;
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _pickDate(BuildContext context, bool isBilling) async {
    final now = DateTime.now();
    final DateTime firstDate;
    final DateTime? initialDate;

    if (isBilling) {
      firstDate = DateTime(2020);
      initialDate = _billingDate ?? now;
    } else {
      // no-op: dueDate is not edited on this screen
      return;
    }

    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: DateTime(2100),
    );

    if (selected != null && mounted) {
      setState(() {
        if (isBilling) {
          _billingDate = selected;
        } else {
          return;
        }
      });
    }
  }

  Future<String?> _showBankSheet(BuildContext context, List<BankModel> banks) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final cs = Theme.of(ctx).colorScheme;
            final filtered =
                banks
                    .where(
                      (b) => b.name.toLowerCase().contains(query.toLowerCase()),
                    )
                    .toList();
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                left: 16,
                right: 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose your bank',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    SearchBar(
                      hintText: context.l10n.search,
                      leading: const Icon(Icons.search),
                      elevation: const WidgetStatePropertyAll(0),
                      onChanged: (v) => setSheetState(() => query = v),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child:
                          filtered.isEmpty
                              ? Center(child: Text(context.l10n.noResultsFound))
                              : ListView.builder(
                                itemCount: filtered.length,
                                itemBuilder: (ctx, i) {
                                  final b = filtered[i];
                                  final selected = _selectedBank?['id'] == b.id;
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: _BankTile(bank: b, size: 40),
                                    title: Text(b.name),
                                    trailing:
                                        selected
                                            ? Icon(
                                              Icons.check,
                                              color: cs.primary,
                                            )
                                            : null,
                                    onTap: () => Navigator.pop(ctx, b.id),
                                  );
                                },
                              ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _cardNameController.dispose();
    _cardNameFocus.dispose();
    _bankNameController.dispose();
    _cardTypeController.dispose();
    _last4DigitsController.dispose();
    _limitController.dispose();
    _gracePeriodController.dispose();
    super.dispose();
  }

  void _selectBank(BankModel b) {
    _selectedBank = {
      'id': b.id,
      'label': b.name,
      'iconPath': b.logoPath ?? '',
    };
    _bankNameController.text = b.name;
  }

  /// Fills the network, and the bank if none was chosen yet.
  void _applySuggestion(PopularCard card, List<BankModel> banks) {
    if (_selectedBank == null) {
      final match =
          banks
              .where((b) => findPopularCard(b.name, card.name) == card)
              .firstOrNull;
      if (match != null) _selectBank(match);
    }
    _setNetwork(card.network);
  }

  Widget _cardNameField(BuildContext context, List<BankModel> banks) {
    return LayoutBuilder(
      builder:
          (context, box) => RawAutocomplete<PopularCard>(
            textEditingController: _cardNameController,
            focusNode: _cardNameFocus,
            displayStringForOption: (c) => c.name,
            optionsBuilder:
                (value) => suggestPopularCards(
                  _selectedBank?['label'],
                  value.text,
                ),
            onSelected: (c) => _applySuggestion(c, banks),
            fieldViewBuilder:
                (context, controller, focusNode, onSubmitted) => TextFormField(
                  controller: controller,
                  focusNode: focusNode,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: context.l10n.cardNameLabel,
                    hintText: 'e.g. Millennia',
                  ),
                  onChanged: (_) => setState(() {}),
                  onFieldSubmitted: (_) => onSubmitted(),
                  validator:
                      (v) =>
                          v == null || v.trim().isEmpty
                              ? context.l10n.validationRequired
                              : null,
                ),
            optionsViewBuilder:
                (context, onSelected, options) => Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: box.maxWidth,
                        maxHeight: 240,
                      ),
                      child: ListView(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        children: [
                          for (final c in options)
                            ListTile(
                              leading: Container(
                                width: 40,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: c.color,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                              title: Text(c.name),
                              subtitle: Text(
                                '${c.bank.toUpperCase()} · ${c.network.name}',
                              ),
                              onTap: () => onSelected(c),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
          ),
    );
  }

  void _setNetwork(CardType type) {
    setState(() {
      _selectedCardType = {
        'id': type.name,
        'label': type.name,
        'iconPath': type.logoPath,
      };
      _cardTypeController.text = type.name;
    });
  }

  void _setGrace(int days) {
    final d = days.clamp(0, 60);
    setState(() {
      _dueGracePeriodDays = d;
      _gracePeriodController.text = d.toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final banks = ref.watch(bankProvider).asData?.value ?? <BankModel>[];
    final isNew = widget.card == null;
    final bank =
        _selectedBank == null
            ? null
            : banks.where((b) => b.id == _selectedBank!['id']).firstOrNull;
    final network = CardType.values.firstWhere(
      (c) => c.name == (_selectedCardType?['id'] ?? _cardTypeController.text),
      orElse: () => CardType.Visa,
    );
    final last4 = _last4DigitsController.text.trim();

    // Preview only — never saved.
    final preview = CreditCardModel(
      userId: widget.user.id,
      name:
          _cardNameController.text.trim().isEmpty
              ? 'Card name'
              : _cardNameController.text.trim(),
      bankId: _selectedBank?['id'],
      last4Digits: last4,
      billingDate: _billingDate ?? DateTime.now(),
      dueDate: DateTime.now(),
      cardType: network,
      creditLimit: 0,
    );

    final due = _billingDate?.dueDateFromBillingGrace(_dueGracePeriodDays);

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
      child: Text(title, style: t.titleMedium),
    );

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          isNew
              ? context.l10n.addCardScreenTitle
              : context.l10n.updateCardScreenTitle,
          style: t.titleMedium,
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            CreditCardFace(
              card: preview,
              bank: bank,
              height: 190,
              pillLabel: isNew ? 'New' : null,
              urgency: DueUrgency.none,
              autoDebit: _isAutoDebitEnabled,
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Live preview of how it looks in your wallet',
                style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            section('Bank & card'),
            FormField<String>(
              validator:
                  (_) =>
                      _selectedBank == null
                          ? context.l10n.validationRequired
                          : null,
              builder:
                  (state) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap:
                            _isSubmitting || banks.isEmpty
                                ? null
                                : () async {
                                  final id = await _showBankSheet(
                                    context,
                                    banks,
                                  );
                                  if (id == null) return;
                                  final b = banks.firstWhere((x) => x.id == id);
                                  setState(() => _selectBank(b));
                                  state.didChange(id);
                                },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color:
                                  state.hasError ? cs.error : cs.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              bank != null
                                  ? _BankTile(bank: bank, size: 40)
                                  : Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: cs.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.account_balance_outlined,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      context.l10n.bankLabel,
                                      style: t.labelMedium?.copyWith(
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    Text(
                                      bank?.name ?? 'Choose your bank',
                                      style: t.titleMedium,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                color: cs.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (state.hasError)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 0, 0),
                          child: Text(
                            state.errorText!,
                            style: t.bodySmall?.copyWith(color: cs.error),
                          ),
                        ),
                    ],
                  ),
            ),
            const SizedBox(height: 12),
            _cardNameField(context, banks),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _last4DigitsController,
                    decoration: InputDecoration(
                      labelText: context.l10n.last4DigitsLabel,
                      counterText: '',
                    ),
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    validator:
                        (v) =>
                            v == null || v.length != 4
                                ? context.l10n.last4DigitsError
                                : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _limitController,
                    decoration: InputDecoration(
                      labelText: context.l10n.creditLimitLabel,
                      prefixText: '₹ ',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    validator: (v) {
                      final value = double.tryParse(v?.trim() ?? '');
                      return value == null || value <= 0
                          ? context.l10n.invalidCreditLimitError
                          : null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.networkLabel,
              style: t.labelLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in CardType.values)
                  ChoiceChip(
                    label: Text(type.name),
                    selected: network == type,
                    onSelected: _isSubmitting ? null : (_) => _setNetwork(type),
                  ),
              ],
            ),
            section('Billing cycle'),
            Material(
              color: cs.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    title: Text('Statement date', style: t.titleSmall),
                    subtitle: const Text(
                      'The day your bank generates the bill',
                    ),
                    trailing: FilledButton.tonalIcon(
                      onPressed:
                          _isSubmitting ? null : () => _pickDate(context, true),
                      icon: const Icon(Icons.calendar_today, size: 16),
                      label: Text(
                        _billingDate == null
                            ? 'Pick'
                            : DateFormat('d MMM').format(_billingDate!),
                      ),
                    ),
                    onTap:
                        _isSubmitting ? null : () => _pickDate(context, true),
                  ),
                  Divider(height: 1, color: cs.outlineVariant),
                  ListTile(
                    title: Text(
                      context.l10n.dueGracePeriod,
                      style: t.titleSmall,
                    ),
                    subtitle: const Text('Days to pay after the statement'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Fewer days',
                          icon: const Icon(Icons.remove),
                          onPressed:
                              _dueGracePeriodDays <= 0
                                  ? null
                                  : () => _setGrace(_dueGracePeriodDays - 1),
                        ),
                        SizedBox(
                          width: 40,
                          child: Text(
                            '$_dueGracePeriodDays',
                            textAlign: TextAlign.center,
                            style: t.titleMedium,
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'More days',
                          icon: const Icon(Icons.add),
                          onPressed:
                              _dueGracePeriodDays >= 60
                                  ? null
                                  : () => _setGrace(_dueGracePeriodDays + 1),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_billingDate != null && due != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: cs.onPrimaryContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Bill on ${DateFormat('d MMM').format(_billingDate!)} → pay by ${DateFormat('d MMM').format(due)}',
                        style: t.bodyMedium?.copyWith(
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Material(
              color: cs.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Text(
                  context.l10n.autoDebitEnabledLabel,
                  style: t.titleSmall,
                ),
                value: _isAutoDebitEnabled,
                onChanged:
                    (v) => setState(() {
                      _isAutoDebitEnabled = v;
                    }),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed:
                    _isSubmitting
                        ? null
                        : () async {
                          final card = await _saveCard(context);
                          if (card != null && context.mounted) {
                            NavigationService.pop(context);
                          }
                        },
                child:
                    _isSubmitting
                        ? const CreditCardColorDotIndicator()
                        : Text(
                          isNew ? 'Add to wallet' : context.l10n.saveButton,
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bank's logo on a white tile (logos are designed for light backgrounds).
class _BankTile extends StatelessWidget {
  const _BankTile({required this.bank, required this.size});
  final BankModel bank;
  final double size;

  @override
  Widget build(BuildContext context) {
    final logo = bank.logoPath;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child:
          logo != null && logo.isNotEmpty
              ? SvgPicture.asset(
                logo,
                placeholderBuilder: (_) => const Icon(Icons.account_balance),
              )
              : const Icon(Icons.account_balance, color: Colors.black54),
    );
  }
}
