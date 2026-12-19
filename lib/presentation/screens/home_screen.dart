import 'package:card_nudge/presentation/screens/setting_screen.dart';
import 'package:card_nudge/presentation/widgets/update_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dashboard_screen.dart';
import 'cards_screen.dart';
import 'due_screen.dart';
import '../providers/credit_card_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/supabase_provider.dart';
import '../providers/user_provider.dart';
import '../providers/router_provider.dart';
import '../providers/bill_detection_provider.dart';
import 'detected_bills_screen.dart';
import 'card_card_form_screen.dart';
import '../widgets/payment_due_entry_bottom_sheet.dart';
import '../../services/navigation_service.dart';
import '../../helper/app_localizations_extension.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Check for app updates after the first frame is rendered.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        UpdateBottomSheet.show(context);
        _syncDetectedBills();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncDetectedBills();
  }

  /// Reads bank messages captured while the app was in the background, and
  /// opens the inbox when launched from the native "Bill found" notification.
  Future<void> _syncDetectedBills() async {
    final notifier = ref.read(billDetectionProvider.notifier);
    await notifier.checkPermissions();
    await notifier.syncNow();
    if (!mounted) return;
    if (await notifier.consumeOpenInboxAction() && mounted) {
      NavigationService.navigateTo(context, const DetectedBillsScreen());
    }
  }

  final List<Widget> _screens = const [
    DashboardScreen(),
    CardsScreen(),
    DueScreen(),
    SettingsScreen(),
  ];

  List<NavigationDestination> _getDestinations(
    BuildContext context,
    int unpaidCount,
  ) {
    return [
      NavigationDestination(
        icon: const Icon(Icons.dashboard_outlined),
        selectedIcon: const Icon(Icons.dashboard),
        label: context.l10n.dashboard,
      ),
      NavigationDestination(
        icon: const Icon(Icons.credit_card_outlined),
        selectedIcon: const Icon(Icons.credit_card),
        label: context.l10n.cards,
      ),
      NavigationDestination(
        icon:
            unpaidCount > 0
                ? Badge.count(
                  count: unpaidCount,
                  child: const Icon(Icons.event_note_outlined),
                )
                : const Icon(Icons.event_note_outlined),
        selectedIcon:
            unpaidCount > 0
                ? Badge.count(
                  count: unpaidCount,
                  child: const Icon(Icons.event_note),
                )
                : const Icon(Icons.event_note),
        label: context.l10n.dues,
      ),
      NavigationDestination(
        icon: const Icon(Icons.settings_outlined),
        selectedIcon: const Icon(Icons.settings),
        label: context.l10n.settings,
      ),
    ];
  }

  /// FAB sheet: the two creation actions the Dashboard also offers.
  void _showQuickAdd(BuildContext context) {
    final user = ref.read(userProvider);
    if (user == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.add_card_rounded),
                  title: Text(context.l10n.buttonAddCard),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    NavigationService.navigateTo(
                      context,
                      CreditCardFormScreen(user: user),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.receipt_long_rounded),
                  title: Text(context.l10n.addPaymentButton),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    NavigationService.showBottomSheet(
                      context: context,
                      builder: (_) => const PaymentDueEntryBottomSheet(),
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  void _showDemoDialog(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.science_outlined, color: Colors.lightBlue),
                const SizedBox(width: 8),
                Text(context.l10n.demoModeActive),
              ],
            ),
            content: Text(context.l10n.demoModeDescription),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.l10n.continueDemo),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  // Wipe demo cards, payments and settings too — clearing only
                  // the user left demo data mixed into the next real login.
                  // signOut() skips all server calls for the demo user.
                  await ref.read(supabaseServiceProvider).signOut();
                  final navContext = notificationNavigatorKey.currentContext;
                  if (navContext != null) {
                    NavigationService.goToRoute(navContext, '/auth');
                  }
                },
                child: Text(context.l10n.exitAndSignIn),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    final isDemo = user?.id == 'demo-user';
    final selectedIndex = ref.watch(homeTabIndexProvider);

    final cardsAsync = ref.watch(creditCardProvider);
    final paymentsAsync = ref.watch(paymentProvider);

    final activeCardIds =
        cardsAsync.valueOrNull
            ?.where((c) => !c.isArchived)
            .map((c) => c.id)
            .toSet() ??
        {};
    final unpaidCount =
        paymentsAsync.valueOrNull
            ?.where((p) => !p.isPaid && activeCardIds.contains(p.cardId))
            .length ??
        0;

    final destinations = _getDestinations(context, unpaidCount);

    // Back from Cards / Dues / Settings goes to the Dashboard first; only from
    // the Dashboard does it leave the app.
    return PopScope(
      canPop: selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(homeTabIndexProvider.notifier).state = 0;
      },
      child: Scaffold(
      body: IndexedStack(index: selectedIndex, children: _screens),
      floatingActionButton:
          selectedIndex == 0 && user != null
              ? FloatingActionButton(
                tooltip: context.l10n.buttonAddCard,
                onPressed: () => _showQuickAdd(context),
                child: const Icon(Icons.add),
              )
              : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        destinations: [
          ...destinations,
          if (isDemo)
            NavigationDestination(
              icon: const Icon(Icons.science_outlined, color: Colors.lightBlue),
              selectedIcon: const Icon(Icons.science, color: Colors.lightBlue),
              label: context.l10n.demoMode,
            ),
        ],
        onDestinationSelected: (index) {
          if (isDemo && index == destinations.length) {
            _showDemoDialog(context);
          } else {
            ref.read(homeTabIndexProvider.notifier).state = index;
          }
        },
      ),
    ),
    );
  }
}
