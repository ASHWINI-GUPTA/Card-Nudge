import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:card_nudge/providers/credit_card_summary_provider.dart';
import 'package:flutter/material.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import '../../services/sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/enums/currency.dart';
import '../../data/enums/language.dart';
import '../../data/enums/sync_status.dart';
import '../../data/hive/models/settings_model.dart';
import '../../services/navigation_service.dart';
import '../providers/credit_card_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/setting_provider.dart';
import '../providers/supabase_provider.dart';
import '../providers/sync_provider.dart';
import '../providers/user_provider.dart';
import '../widgets/data_sync_progress_bar.dart';
import '../widgets/status_pill.dart';
import '../widgets/app_version_information_tile.dart';
import 'emi_calculator_screen.dart';
import '../widgets/bill_detection/bill_detection_settings_section.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final syncStatus = ref.watch(syncStatusProvider);

    return Scaffold(
      appBar: const PreferredSize(
        preferredSize: Size.fromHeight(2),
        child: SafeArea(child: DataSynchronizationProgressBar()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 16),
              child: Text(
                context.l10n.settingsScreenTitle,
                style: theme.textTheme.headlineMedium,
              ),
            ),
            // 1. Account Profile Hero Card
            _buildAccountCard(context, ref),

            const SizedBox(height: 12),
            _buildGroupCard(
              context: context,
              children: [
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.sync,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.syncData,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    syncStatus == SyncStatus.syncing
                        ? context.l10n.syncDataInProgress
                        : context.l10n.syncDataSubtitle,
                  ),
                  trailing: FilledButton.tonal(
                    onPressed:
                        syncStatus == SyncStatus.syncing ||
                                // Demo data is local-only.
                                ref.watch(userProvider)?.id ==
                                    SyncService.demoUserId
                            ? null
                            : () async {
                              final outcome =
                                  await ref.read(syncControllerProvider).sync();
                              if (!context.mounted) return;
                              final message = switch (outcome) {
                                SyncOutcome.synced =>
                                  context.l10n.syncDataSuccess,
                                // Failed records stay pending and are
                                // retried; no need to leave the screen.
                                SyncOutcome.failed => context.l10n.syncDataError,
                                SyncOutcome.skipped => null,
                              };
                              if (message != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  AppSnackBar(content: Text(message)),
                                );
                              }
                            },
                    child:
                        syncStatus == SyncStatus.syncing
                            ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : Text(context.l10n.syncData),
                  ),
                ),
              ],
            ),

            // 3. Credit Health & Alerts
            _buildSectionHeader(
              context,
              'Reminders',
              icon: Icons.shield_outlined,
            ),
            _buildGroupCard(
              context: context,
              children: [
                _buildUtilizationThresholdCard(context, ref, settings),
                _buildDivider(theme),
                _buildPaymentRemindersTile(context, ref, settings),
                _buildDivider(theme),
                _buildReminderTimeTile(context, ref, settings),
              ],
            ),

            // Bill detection (bank SMS & bank-app notifications)
            _buildSectionHeader(
              context,
              'Bill detection',
              icon: Icons.mark_email_read_outlined,
            ),
            _buildGroupCard(
              context: context,
              children: const [BillDetectionSettingsTiles()],
            ),

            // 4. Financial Tools
            _buildSectionHeader(
              context,
              'Tools',
              icon: Icons.calculate_outlined,
            ),
            _buildGroupCard(
              context: context,
              children: [
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.calculate_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: const Text(
                    'EMI & No-Cost EMI Calculator',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Calculate EMIs, true costs, & foreclosure',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    NavigationService.navigateTo(
                      context,
                      const EmiCalculatorScreen(),
                    );
                  },
                ),
              ],
            ),

            // 2. Preferences (Theme, Currency, Language)
            _buildSectionHeader(
              context,
              'Preferences',
              icon: Icons.tune_rounded,
            ),
            _buildGroupCard(
              context: context,
              children: [
                _buildThemeSelector(context, ref, settings),
                _buildDivider(theme),
                _buildCurrencyTile(context, ref, settings),
                _buildDivider(theme),
                _buildLanguageTile(context, ref, settings),
              ],
            ),

            // 5. Data & Synchronization
            _buildSectionHeader(
              context,
              'Data',
              icon: Icons.cloud_outlined,
            ),
            _buildGroupCard(
              context: context,
              children: [
                SwitchListTile(
                  secondary: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.cloud_sync_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.syncPreference,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(context.l10n.syncPreferenceSubtitle),
                  value: settings.syncSettings,
                  onChanged: (value) {
                    ref
                        .read(settingsProvider.notifier)
                        .updateSyncPreference(value);
                  },
                ),
              ],
            ),

            // 7. About & Community
            _buildSectionHeader(
              context,
              'About',
              icon: Icons.info_outline,
            ),
            _buildGroupCard(
              context: context,
              children: [
                AppVersionInformationTile(),
                _buildDivider(theme),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.lightbulb_outline,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.suggestFeature,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(context.l10n.suggestFeatureSubtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final Uri emailLaunchUri = Uri(
                      scheme: 'mailto',
                      path: 'ashwini@fnlsg.in',
                      queryParameters: {
                        'subject': 'Feature Suggestion for Credit Card Manager',
                      },
                    );
                    await launchUrl(emailLaunchUri);
                  },
                ),
                _buildDivider(theme),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.public_rounded,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.website,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('https://nudge.fnlsg.in'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () {
                    launchUrl(Uri.parse('https://nudge.fnlsg.in'));
                  },
                ),
                _buildDivider(theme),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.email_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.developerEmail,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('ashwini@fnlsg.in'),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () {
                    launchUrl(
                      Uri(scheme: 'mailto', path: 'ashwini@fnlsg.in'),
                    );
                  },
                ),
                _buildDivider(theme),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.description_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.termsConditions,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    launchUrl(Uri.parse('https://nudge.fnlsg.in/terms'));
                  },
                ),
                _buildDivider(theme),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.privacy_tip_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(
                    context.l10n.privacyPolicy,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    launchUrl(Uri.parse('https://nudge.fnlsg.in/privacy'));
                  },
                ),
              ],
            ),
            // 6. Danger Zone
            _buildSectionHeader(
              context,
              'Danger zone',
              icon: Icons.warning_amber_rounded,
              color: theme.colorScheme.error,
            ),
            Card(
              elevation: 0,
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.cleaning_services_outlined,
                    color: theme.colorScheme.error,
                  ),
                ),
                title: Text(
                  context.l10n.clearData,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.error,
                  ),
                ),
                subtitle: Text(
                  'Erase on-device cache and reset app data',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.error.withValues(alpha: 0.8),
                  ),
                ),
                trailing: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                    side: BorderSide(
                      color: theme.colorScheme.error.withValues(alpha: 0.5),
                    ),
                  ),
                  onPressed: () => _showClearDataDialog(context, ref),
                  child: Text(context.l10n.clearButton),
                ),
                onTap: () => _showClearDataDialog(context, ref),
              ),
            ),

            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: const Icon(Icons.logout),
                label: Text(context.l10n.logout),
                onPressed: () async {
                  await ref.read(supabaseServiceProvider).signOut();
                  if (context.mounted) {
                    NavigationService.goToRoute(context, '/auth');
                  }
                },
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ── Account Profile Hero Card ──────────────────────────────────────
  Widget _buildAccountCard(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDemo = user?.id == 'demo-user';
    final name =
        user != null ? '${user.firstName} ${user.lastName}'.trim() : 'User';
    final email = user?.email ?? '';

    String initials = '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      initials = (parts[0][0] + parts[1][0]).toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      initials = parts[0][0].toUpperCase();
    }

    final cards = (ref.watch(creditCardProvider).valueOrNull ?? [])
        .where((c) => !c.isArchived)
        .toList();
    final paid = (ref.watch(paymentProvider).valueOrNull ?? [])
        .where((p) => p.isPaid && p.paymentDate != null)
        .toList()
      ..sort((a, b) => b.paymentDate!.compareTo(a.paymentDate!));
    bool onTime(p) => !p.paymentDate!.isAfter(
          DateTime(p.dueDate.year, p.dueDate.month, p.dueDate.day, 23, 59, 59),
        );
    final onTimePct = paid.isEmpty
        ? '—'
        : '${(paid.where(onTime).length * 100 / paid.length).round()}%';
    var streak = 0;
    for (final p in paid) {
      if (!onTime(p)) break;
      streak++;
    }

    Widget stat(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(value, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: const Alignment(0.6, 1),
          colors: [
            Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.26),
              scheme.surfaceContainer,
            ),
            scheme.surfaceContainer,
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: scheme.primaryContainer,
                backgroundImage: user?.avatarLink != null
                    ? NetworkImage(user!.avatarLink!)
                    : null,
                child: user?.avatarLink == null
                    ? Text(
                        initials,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: scheme.onPrimaryContainer,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              StatusPill(
                isDemo ? 'Demo' : 'Synced',
                kind: isDemo ? PillKind.neutral : PillKind.ok,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('Cards', '${cards.length}'),
              const SizedBox(width: 8),
              stat('On-time', onTimePct),
              const SizedBox(width: 8),
              stat('Streak', '$streak'),
            ],
          ),
        ],
      ),
    );
  }

  // ── Theme Selector (SegmentedButton) ──────────────────────────────
  Widget _buildThemeSelector(
    BuildContext context,
    WidgetRef ref,
    SettingsModel settings,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_outlined, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                context.l10n.theme,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined, size: 18),
                  label: Text(context.l10n.system),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined, size: 18),
                  label: Text(context.l10n.light),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined, size: 18),
                  label: Text(context.l10n.dark),
                ),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (newSelection) {
                if (newSelection.isNotEmpty) {
                  ref
                      .read(settingsProvider.notifier)
                      .updateTheme(newSelection.first);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Currency Tile ──────────────────────────────────────────────────
  Widget _buildCurrencyTile(
    BuildContext context,
    WidgetRef ref,
    SettingsModel settings,
  ) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.currency_rupee_rounded,
          color: theme.colorScheme.primary,
        ),
      ),
      title: Text(
        context.l10n.currency,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: const Text('Default currency for card limits & dues'),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              settings.currency == Currency.INR ? 'INR (₹)' : 'USD (\$)',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
      onTap: () => _showCurrencyPicker(context, ref, settings.currency),
    );
  }

  void _showCurrencyPicker(
    BuildContext context,
    WidgetRef ref,
    Currency current,
  ) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  child: Text(
                    context.l10n.currency,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ...Currency.values.map((currency) {
                  final isSelected = currency == current;
                  return ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color:
                            isSelected
                                ? theme.colorScheme.primaryContainer
                                : theme.colorScheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        currency.symbol,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color:
                              isSelected
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    title: Text(
                      currency == Currency.INR
                          ? 'Indian Rupee (INR)'
                          : 'US Dollar (USD)',
                      style: TextStyle(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    trailing:
                        isSelected
                            ? Icon(
                              Icons.check_circle,
                              color: theme.colorScheme.primary,
                            )
                            : null,
                    onTap: () {
                      ref
                          .read(settingsProvider.notifier)
                          .updateCurrency(currency);
                      Navigator.pop(context);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Language Tile ──────────────────────────────────────────────────
  Widget _buildLanguageTile(
    BuildContext context,
    WidgetRef ref,
    SettingsModel settings,
  ) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.language, color: theme.colorScheme.primary),
      ),
      title: Text(
        context.l10n.language,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: const Text('Display language for menus and alerts'),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              settings.language == Language.English
                  ? context.l10n.english
                  : context.l10n.hindi,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
      onTap: () => _showLanguagePicker(context, ref, settings.language),
    );
  }

  void _showLanguagePicker(
    BuildContext context,
    WidgetRef ref,
    Language current,
  ) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  child: Text(
                    context.l10n.language,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ...Language.values.map((lang) {
                  final isSelected = lang == current;
                  return ListTile(
                    leading: Text(
                      lang == Language.English ? '🇺🇸' : '🇮🇳',
                      style: const TextStyle(fontSize: 24),
                    ),
                    title: Text(
                      lang == Language.English
                          ? context.l10n.english
                          : context.l10n.hindi,
                      style: TextStyle(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    trailing:
                        isSelected
                            ? Icon(
                              Icons.check_circle,
                              color: theme.colorScheme.primary,
                            )
                            : null,
                    onTap: () {
                      ref.read(settingsProvider.notifier).updateLanguage(lang);
                      Navigator.pop(context);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Credit Utilization Threshold Card (NEW) ────────────────────────
  Widget _buildUtilizationThresholdCard(
    BuildContext context,
    WidgetRef ref,
    SettingsModel settings,
  ) {
    final theme = Theme.of(context);
    final threshold = settings.utilizationAlertThreshold ?? 30;

    Color badgeColor;
    String badgeText;
    if (threshold <= 30) {
      badgeColor = Colors.green;
      badgeText = '$threshold% Recommended';
    } else if (threshold <= 50) {
      badgeColor = Colors.orange;
      badgeText = '$threshold% Moderate';
    } else {
      badgeColor = Colors.red;
      badgeText = '$threshold% High Risk';
    }

    const presets = [20, 30, 40, 50];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.speed, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.utilizationAlert,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.utilizationAlertDescription,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children:
                presets.map((p) {
                  final isSelected = threshold == p;
                  return ChoiceChip(
                    label: Text(p == 30 ? '30% (Best)' : '$p%'),
                    selected: isSelected,
                    onSelected: (_) {
                      ref
                          .read(settingsProvider.notifier)
                          .updateUtilizationAlertThreshold(p);
                    },
                  );
                }).toList(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('10%', style: theme.textTheme.labelSmall),
              Expanded(
                child: Slider(
                  value: threshold.toDouble().clamp(10.0, 90.0),
                  min: 10,
                  max: 90,
                  divisions: 16,
                  label: '$threshold%',
                  onChanged: (val) {
                    ref
                        .read(settingsProvider.notifier)
                        .updateUtilizationAlertThreshold(val.round());
                  },
                ),
              ),
              Text('90%', style: theme.textTheme.labelSmall),
            ],
          ),
        ],
      ),
    );
  }

  // ── Payment Reminders Switch ───────────────────────────────────────
  Widget _buildPaymentRemindersTile(
    BuildContext context,
    WidgetRef ref,
    SettingsModel settings,
  ) {
    final theme = Theme.of(context);
    return SwitchListTile(
      secondary: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          settings.notificationsEnabled
              ? Icons.notifications_active_outlined
              : Icons.notifications_off_outlined,
          color: theme.colorScheme.primary,
        ),
      ),
      title: Text(
        context.l10n.paymentReminders,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: const Text('Get notified before card payments are due'),
      value: settings.notificationsEnabled,
      onChanged: (value) {
        ref.read(settingsProvider.notifier).updateNotifications(value);
      },
    );
  }

  // ── Reminder Time Tile ─────────────────────────────────────────────
  Widget _buildReminderTimeTile(
    BuildContext context,
    WidgetRef ref,
    SettingsModel settings,
  ) {
    final theme = Theme.of(context);
    final isEnabled = settings.notificationsEnabled;

    return ListTile(
      enabled: isEnabled,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer.withValues(
            alpha: isEnabled ? 0.5 : 0.2,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.alarm,
          color:
              isEnabled
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.38),
        ),
      ),
      title: Text(
        context.l10n.reminderTime,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color:
              isEnabled
                  ? null
                  : theme.colorScheme.onSurface.withValues(alpha: 0.38),
        ),
      ),
      subtitle: const Text('Daily alert delivery time'),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: isEnabled ? 0.5 : 0.2,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(
              alpha: isEnabled ? 0.5 : 0.2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.schedule,
              size: 16,
              color:
                  isEnabled
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface.withValues(alpha: 0.38),
            ),
            const SizedBox(width: 6),
            Text(
              settings.reminderTime.format(context),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color:
                    isEnabled
                        ? null
                        : theme.colorScheme.onSurface.withValues(alpha: 0.38),
              ),
            ),
          ],
        ),
      ),
      onTap:
          isEnabled
              ? () async {
                final time = await showTimePicker(
                  context: context,
                  initialTime: settings.reminderTime,
                );
                if (time != null) {
                  ref
                      .read(settingsProvider.notifier)
                      .updateReminderTime(time);
                }
              }
              : null,
    );
  }

  // ── Helper Widgets ─────────────────────────────────────────────────
  Widget _buildSectionHeader(
    BuildContext context,
    String title, {
    IconData? icon,
    Color? color,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 22),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: color ?? theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildGroupCard({
    required BuildContext context,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _buildDivider(ThemeData theme) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 16,
      endIndent: 16,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
    );
  }

  void _showClearDataDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(context.l10n.clearData),
            content: Text(context.l10n.clearDataConfirm),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.cancel),
              ),
              TextButton(
                onPressed: () {
                  ref.watch(paymentProvider.notifier).reset();
                  ref.watch(creditCardProvider.notifier).reset();
                  ref.watch(creditCardSummariesProvider.notifier).reset();

                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    AppSnackBar(content: Text(context.l10n.clearDataSuccess)),
                  );
                },
                child: Text(
                  context.l10n.delete,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
    );
  }
}
