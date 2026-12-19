import 'dart:async';

import 'package:card_nudge/data/enums/entities.dart';
import 'package:card_nudge/data/hive/models/delete_queue_entry.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/enums/card_type.dart';
import '../helper/date_extension.dart';
import '../data/enums/currency.dart';
import '../data/enums/language.dart';
import '../data/hive/models/bank_model.dart';
import '../data/hive/models/credit_card_model.dart';
import '../data/hive/models/credit_card_summary_model.dart';
import '../data/hive/models/payment_model.dart';
import '../data/hive/models/settings_model.dart';

enum SyncState { idle, switchingUser, syncing, ready, offline, error }

/// Thrown when one or more parts of a sync failed. Everything that could be
/// synced was synced; failed records stay `syncPending` and are retried on the
/// next run.
class SyncException implements Exception {
  final List<String> errors;
  SyncException(this.errors);

  @override
  String toString() => 'SyncException: ${errors.join('; ')}';
}

class SyncService {
  final SupabaseClient supabase;
  final Box<BankModel> bankBox;
  final Box<CreditCardModel> cardBox;
  final Box<CreditCardSummaryModel> cardSummaryBox;
  final Box<PaymentModel> paymentBox;
  final Box<SettingsModel> settingsBox;
  final Connectivity connectivity;
  final Box<DeleteQueueEntry> deleteQueueBox;

  static const String defaultSettingId = '00000000-0000-0000-0000-000000000000';
  static const String demoUserId = 'demo-user';

  SyncState _syncState = SyncState.idle;

  /// The sync currently running, if any. Every caller that asks for a sync
  /// while one is running shares this future instead of starting a second,
  /// concurrent sync (concurrent syncs used to overwrite each other's results).
  Future<void>? _inFlight;

  /// Set when a sync is requested while one is already running, so the
  /// running sync does one more pass and picks up the newer local changes.
  bool _rerunRequested = false;

  DateTime? _lastSuccessfulSync;

  SyncService({
    required this.supabase,
    required this.bankBox,
    required this.cardBox,
    required this.cardSummaryBox,
    required this.paymentBox,
    required this.settingsBox,
    required this.connectivity,
    required this.deleteQueueBox,
  });

  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  SyncState get syncState => _syncState;

  bool get isSwitchingUser => _syncState == SyncState.switchingUser;

  bool get isSyncing => _inFlight != null;

  bool get isReady => _syncState == SyncState.ready;

  DateTime? get lastSuccessfulSync => _lastSuccessfulSync;

  void _setState(SyncState state) {
    _syncState = state;
  }

  /// True while the app is running the local-only demo account.
  bool get isDemoActive {
    if (settingsBox.isNotEmpty &&
        settingsBox.values.first.userId == demoUserId) {
      return true;
    }
    return cardBox.values.any((card) => card.userId == demoUserId);
  }

  /// Whether a server sync makes sense right now (signed in, not demo).
  bool get canSync => supabase.auth.currentUser != null && !isDemoActive;

  // ---------------------------------------------------------------------------
  // Initialization
  // ---------------------------------------------------------------------------

  bool isInitialized(String? currentUserId) {
    if (currentUserId == null) {
      return false;
    }

    if (settingsBox.isEmpty) {
      return false;
    }

    final localSettings = settingsBox.values.first;

    if (localSettings.isDefaultSetting) {
      return false;
    }

    if (localSettings.userId != currentUserId) {
      return false;
    }

    // Default banks are required by the application.
    final hasDefaultBanks = bankBox.values.any((bank) => bank.isDefault);

    if (!hasDefaultBanks) {
      return false;
    }

    // Data left behind by another account (or by demo mode) means this
    // device was never initialised for the current user.
    final hasForeignData =
        cardBox.values.any((card) => card.userId != currentUserId) ||
        paymentBox.values.any((payment) => payment.userId != currentUserId);

    if (hasForeignData) {
      return false;
    }

    return true;
  }

  Future<bool> isOnline() async {
    // connectivity_plus >= 6 returns a list of active connection types.
    final results = await connectivity.checkConnectivity();
    return results.any((result) => result != ConnectivityResult.none);
  }

  // ---------------------------------------------------------------------------
  // Main sync
  // ---------------------------------------------------------------------------

  /// Pulls server changes and pushes local changes.
  ///
  /// Safe to call from anywhere and as often as needed: concurrent calls are
  /// coalesced into the running sync, which then does one more pass so that
  /// changes made while it was running are pushed too.
  Future<void> syncData() {
    final running = _inFlight;
    if (running != null) {
      _rerunRequested = true;
      return running;
    }

    final future = _runSyncLoop();
    _inFlight = future;
    return future.whenComplete(() => _inFlight = null);
  }

  Future<void> _runSyncLoop() async {
    do {
      _rerunRequested = false;
      await _syncOnce();
    } while (_rerunRequested);
  }

  Future<void> _syncOnce() async {
    if (isDemoActive) {
      debugPrint('SyncService: Demo mode - skipping server sync.');
      return;
    }

    if (!await isOnline()) {
      debugPrint('SyncService: Offline - skipping sync.');
      _setState(SyncState.offline);
      return;
    }

    final userId = supabase.auth.currentUser?.id;

    if (userId == null) {
      debugPrint('SyncService: User not authenticated - skipping sync.');
      return;
    }

    _setState(SyncState.syncing);

    try {
      await _ensureFreshSession();
    } catch (e) {
      debugPrint('SyncService: Session refresh failed: $e');
      _setState(SyncState.error);
      rethrow;
    }

    final errors = <String>[];

    Future<void> step(String name, Future<void> Function() run) async {
      try {
        await run();
      } catch (e, stackTrace) {
        debugPrint('SyncService: $name failed: $e');
        debugPrintStack(stackTrace: stackTrace);
        errors.add('$name: $e');
      }
    }

    /*
     * Default banks are reference/master data. They are NOT part of the
     * user's `banks` table and are synchronized separately.
     */
    await step('default banks', _syncDefaultBanks);

    /*
     * Process pending deletes before pulling server state, so deleted
     * records are not pulled back down.
     */
    await step('delete queue', _processDeleteQueue);

    /*
     * User-owned data. Each step runs even if an earlier one failed, so one
     * bad record no longer blocks every other change from syncing.
     */
    await step('banks', () => _syncBanks(userId, errors));
    await step('cards', () => _syncCards(userId, errors));
    await step('payments', () => _syncPayments(userId, errors));
    await step('card summaries', () => _syncCardSummaries(userId, errors));
    await step('settings', () => _syncSettings(userId));

    if (errors.isNotEmpty) {
      _setState(SyncState.error);
      throw SyncException(errors);
    }

    _lastSuccessfulSync = DateTime.now();
    _setState(SyncState.ready);
    debugPrint('SyncService: Sync completed successfully.');
  }

  /// On a cold start the stored access token is often already expired; every
  /// query would then fail with "JWT expired" and the start-up sync silently
  /// did nothing.
  Future<void> _ensureFreshSession() async {
    final session = supabase.auth.currentSession;
    if (session == null) return;

    final expiresAt = session.expiresAt;
    final aboutToExpire =
        expiresAt != null &&
        DateTime.fromMillisecondsSinceEpoch(
          expiresAt * 1000,
        ).isBefore(DateTime.now().add(const Duration(seconds: 30)));

    if (session.isExpired || aboutToExpire) {
      await supabase.auth.refreshSession();
    }
  }

  /// Billing and due dates are calendar days, not instants. They are sent
  /// as `YYYY-MM-DD` so the day survives any column type and time zone (the
  /// old `toUtc()` value turned a 15th in IST into `14th 18:30Z`).
  static String formatCalendarDate(DateTime date) {
    final d = date.calendarDate;
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Reads a billing/due date written by either format:
  /// * `YYYY-MM-DD` or a UTC-midnight timestamp (new format) -> that day;
  /// * any other timestamp (old format: local midnight converted to UTC)
  ///   -> the local day that instant falls on.
  static DateTime parseCalendarDate(String value) {
    final parsed = DateTime.parse(value);
    if (!value.contains('T') && !value.contains(' ')) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }
    final utc = parsed.toUtc();
    final isUtcMidnight =
        utc.hour == 0 && utc.minute == 0 && utc.second == 0 &&
        utc.millisecond == 0;
    if (isUtcMidnight) {
      return DateTime(utc.year, utc.month, utc.day);
    }
    return parsed.calendarDate;
  }

  Set<String> _pendingDeleteIds() =>
      deleteQueueBox.values.map((entry) => entry.id).toSet();

  /// Clears `syncPending` on a record after it was pushed, unless the user
  /// changed it again while the push was in flight (then it stays pending and
  /// the newer version is pushed on the next pass).
  bool _unchangedSincePush(DateTime? currentUpdatedAt, DateTime pushedAt) =>
      currentUpdatedAt != null && currentUpdatedAt.isAtSameMomentAs(pushedAt);

  // ---------------------------------------------------------------------------
  // Initial sync
  // ---------------------------------------------------------------------------

  Future<void> initialSync(String userId) async {
    // Never wipe local data while another sync is still writing to it.
    final running = _inFlight;
    if (running != null) {
      try {
        await running;
      } catch (_) {}
    }

    _setState(SyncState.switchingUser);

    try {
      // Always remove whatever user/demo data is currently
      // present before initializing the requested user.
      await _clearUserData();

      // Default banks are system/reference data.
      await _syncDefaultBanks();

      if (userId == demoUserId) {
        await _seedDemoData(userId);
        _setState(SyncState.ready);
        return;
      }

      if (!await isOnline()) {
        _setState(SyncState.offline);
        return;
      }

      await _prepareSettingsForUser(userId);
    } catch (e) {
      _setState(SyncState.error);
      rethrow;
    }

    try {
      await syncData();
    } on SyncException catch (e) {
      // Whatever could be pulled is in place; the rest is retried by the
      // next background sync, so don't block the user on the error screen.
      debugPrint('SyncService: Initial sync partially failed: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // User data cleanup
  // ---------------------------------------------------------------------------

  Future<void> _clearUserData() async {
    /*
     * DEFAULT BANKS MUST NEVER BE CLEARED.
     *
     * Only remove user-owned banks.
     */
    final userBanks =
        bankBox.values
            .where((bank) => !bank.isDefault)
            .map((bank) => bank.id)
            .toList();

    await bankBox.deleteAll(userBanks);

    await cardBox.clear();
    await paymentBox.clear();
    await cardSummaryBox.clear();

    /*
     * Pending deletes belong to the previous user and must never run
     * against the new account.
     */
    await deleteQueueBox.clear();
  }

  // ---------------------------------------------------------------------------
  // Delete queue
  // ---------------------------------------------------------------------------

  /// Children are deleted before parents so foreign keys don't reject the
  /// card delete while its payments still exist.
  static const _deleteOrder = [Entities.payment, Entities.card];

  Future<void> _processDeleteQueue() async {
    if (deleteQueueBox.isEmpty) {
      return;
    }

    debugPrint(
      'SyncService: Processing ${deleteQueueBox.length} pending deletes.',
    );

    final grouped = <Entities, List<String>>{};

    for (final entry in deleteQueueBox.values) {
      grouped.putIfAbsent(entry.entityType, () => []).add(entry.id);
    }

    final failures = <String>[];

    for (final entityType in _deleteOrder) {
      final idsToDelete = grouped[entityType];

      if (idsToDelete == null || idsToDelete.isEmpty) {
        continue;
      }

      try {
        await supabase
            .from(entityType.table)
            .delete()
            .inFilter('id', idsToDelete);

        debugPrint(
          'SyncService: Deleted ${idsToDelete.length} '
          'records from ${entityType.table}.',
        );

        final keys =
            deleteQueueBox.keys
                .where((key) {
                  final entry = deleteQueueBox.get(key);
                  return entry != null &&
                      entry.entityType == entityType &&
                      idsToDelete.contains(entry.id);
                })
                .toList();

        await deleteQueueBox.deleteAll(keys);
      } catch (e) {
        // Failed deletes stay queued and are retried on the next sync.
        failures.add('${entityType.table}: $e');
      }
    }

    if (failures.isNotEmpty) {
      throw Exception(failures.join('; '));
    }
  }

  // ---------------------------------------------------------------------------
  // Default banks
  // ---------------------------------------------------------------------------

  Future<void> _syncDefaultBanks() async {
    bool fetchedFromServer = false;

    /*
     * First attempt to fetch the authoritative master list.
     */
    if (await isOnline()) {
      try {
        final defaultBanksData = await supabase.from('default_banks').select();

        if (defaultBanksData.isNotEmpty) {
          for (final data in defaultBanksData) {
            final bank = BankModel(
              id: data['id'],
              userId: '',
              name: data['name'],
              code: data['code'],
              logoPath: data['logo_path'],
              supportNumber: data['support_number'],
              website: data['website'],
              isFavorite: data['is_favorite'] ?? false,
              colorHex: data['color_hex'],
              priority: data['priority'],
              createdAt: DateTime.parse(data['created_at']),
              updatedAt: DateTime.parse(data['updated_at']),
              syncPending: false,
              isDefault: true,
            );

            final existing = bankBox.get(bank.id);
            if (existing == null ||
                !existing.isDefault ||
                !existing.updatedAt.isAtSameMomentAs(bank.updatedAt)) {
              await bankBox.put(bank.id, bank);
            }
          }

          fetchedFromServer = true;

          debugPrint(
            'SyncService: Loaded ${defaultBanksData.length} '
            'default banks from server.',
          );
        } else {
          debugPrint(
            'SyncService: default_banks table is empty. '
            'Using local fallback.',
          );
        }
      } catch (e) {
        debugPrint('SyncService: Could not fetch default banks: $e');
      }
    }

    /*
     * Local fallback.
     *
     * This guarantees that the application always has the
     * required default banks.
     */
    if (!fetchedFromServer && !bankBox.values.any((bank) => bank.isDefault)) {
      await _seedLocalDefaultBanks();
    }

    /*
     * Final invariant check.
     */
    final hasDefaultBanks = bankBox.values.any((bank) => bank.isDefault);

    if (!hasDefaultBanks) {
      throw StateError('SyncService: No default banks are available.');
    }
  }

  Future<void> _seedLocalDefaultBanks() async {
    final mockBanks = [
      {
        'id': '66fd4a8d-6dcd-482b-baea-26f1d6ab4b97',
        'name': 'HDFC Bank',
        'code': 'HDFC',
        'logo_path': 'assets/bank_icons/HDFC.svg',
        'support_number': '1800 202 6161',
        'website': 'https://www.hdfcbank.com',
        'color_hex': 'FF0066B2',
        'priority': 1,
      },
      {
        'id': '127e2473-92dd-4ea3-9322-37dc2199781c',
        'name': 'ICICI Bank',
        'code': 'ICICI',
        'logo_path': 'assets/bank_icons/ICICI.svg',
        'support_number': '1800 1080',
        'website': 'https://www.icicibank.com',
        'color_hex': 'FFFF7E00',
        'priority': 2,
      },
      {
        'id': 'fddafe1f-9315-46cf-9785-16abe47d5e52',
        'name': 'SBI Card',
        'code': 'SBI',
        'logo_path': 'assets/bank_icons/SBI.svg',
        'support_number': '1800 1234',
        'website': 'https://www.onlinesbi.com',
        'color_hex': 'FF1F5D36',
        'priority': 3,
      },
    ];

    for (final data in mockBanks) {
      final bank = BankModel(
        id: data['id'] as String,
        userId: '',
        name: data['name'] as String,
        code: data['code'] as String,
        logoPath: data['logo_path'] as String,
        supportNumber: data['support_number'] as String,
        website: data['website'] as String,
        isFavorite: false,
        colorHex: data['color_hex'] as String,
        priority: data['priority'] as int,
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        syncPending: false,
        isDefault: true,
      );

      await bankBox.put(bank.id, bank);
    }

    debugPrint('SyncService: Loaded local fallback default banks.');
  }

  // ---------------------------------------------------------------------------
  // Pull rules (all entities)
  // ---------------------------------------------------------------------------
  //
  // * A local record with `syncPending` is the user's latest edit on this
  //   device: it is kept and pushed, never overwritten by the pull.
  // * Otherwise the server is the source of truth and wins whenever its
  //   version differs (`updated_at` not identical). Previously the pull only
  //   applied server rows that were *newer* than the local copy, and every
  //   push bumped the local `updatedAt` to "now" — so edits from another
  //   device were silently skipped, and device clock skew made it worse.
  // * Records waiting in the delete queue are never pulled back.

  // ---------------------------------------------------------------------------
  // Banks
  // ---------------------------------------------------------------------------

  Future<void> _syncBanks(String userId, List<String> errors) async {
    final serverBanks = await supabase
        .from('banks')
        .select()
        .eq('user_id', userId);

    for (final serverBank in serverBanks) {
      final localBank = bankBox.get(serverBank['id']);
      final serverUpdatedAt = DateTime.parse(serverBank['updated_at']);

      if (localBank != null &&
          (localBank.syncPending ||
              localBank.updatedAt.isAtSameMomentAs(serverUpdatedAt))) {
        continue;
      }

      final bank = BankModel(
        id: serverBank['id'],
        userId: serverBank['user_id'],
        name: serverBank['name'],
        code: serverBank['code'],
        logoPath: serverBank['logo_path'],
        supportNumber: serverBank['support_number'],
        website: serverBank['website'],
        isFavorite: serverBank['is_favorite'] ?? false,
        colorHex: serverBank['color_hex'],
        priority: serverBank['priority'],
        createdAt: DateTime.parse(serverBank['created_at']),
        updatedAt: serverUpdatedAt,
        syncPending: false,
        isDefault: false,
      );

      await bankBox.put(bank.id, bank);
    }

    /*
     * Delete local user banks that no longer exist on server.
     *
     * NEVER delete default banks.
     */
    final serverBankIds = serverBanks.map((bank) => bank['id']).toSet();

    final localBanksToDelete =
        bankBox.values
            .where(
              (bank) =>
                  !bank.isDefault &&
                  !bank.syncPending &&
                  bank.userId == userId &&
                  !serverBankIds.contains(bank.id),
            )
            .map((bank) => bank.id)
            .toList();

    await bankBox.deleteAll(localBanksToDelete);

    /*
     * Push local changes.
     */
    final pendingBanks =
        bankBox.values
            .where(
              (bank) =>
                  !bank.isDefault && bank.userId == userId && bank.syncPending,
            )
            .toList();

    for (final localBank in pendingBanks) {
      final pushedAt = localBank.updatedAt;
      try {
        await supabase.from('banks').upsert({
          'id': localBank.id,
          'user_id': localBank.userId,
          'name': localBank.name,
          'code': localBank.code,
          'logo_path': localBank.logoPath,
          'support_number': localBank.supportNumber,
          'website': localBank.website,
          'is_favorite': localBank.isFavorite,
          'color_hex': localBank.colorHex,
          'priority': localBank.priority,
          'created_at': localBank.createdAt.toUtc().toIso8601String(),
          'updated_at': pushedAt.toUtc().toIso8601String(),
        });

        final current = bankBox.get(localBank.id);
        if (current != null &&
            _unchangedSincePush(current.updatedAt, pushedAt)) {
          await bankBox.put(
            current.id,
            current.copyWith(syncPending: false, updatedAt: pushedAt),
          );
        }
      } catch (e) {
        errors.add('bank ${localBank.id}: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Cards
  // ---------------------------------------------------------------------------

  Future<void> _syncCards(String userId, List<String> errors) async {
    final serverCards = await supabase
        .from('cards')
        .select()
        .eq('user_id', userId);

    final pendingDeletes = _pendingDeleteIds();

    for (final serverCard in serverCards) {
      final id = serverCard['id'] as String;
      if (pendingDeletes.contains(id)) continue;

      final localCard = cardBox.get(id);
      final serverUpdatedAt = DateTime.parse(serverCard['updated_at']);

      if (localCard != null &&
          (localCard.syncPending ||
              localCard.updatedAt.isAtSameMomentAs(serverUpdatedAt))) {
        continue;
      }

      final card = CreditCardModel(
        id: id,
        userId: serverCard['user_id'],
        name: serverCard['name'],
        bankId: serverCard['bank_id'],
        last4Digits: serverCard['last_4_digits'],
        billingDate: parseCalendarDate(serverCard['billing_date']),
        dueDate: parseCalendarDate(serverCard['due_date']),
        cardType: CardType.values.firstWhere(
          (e) => e.name == serverCard['card_type'],
          orElse: () => CardType.Visa,
        ),
        creditLimit: (serverCard['credit_limit'] as num?)?.toDouble() ?? 0.0,
        currentUtilization:
            (serverCard['current_utilization'] as num?)?.toDouble() ?? 0.0,
        createdAt: DateTime.parse(serverCard['created_at']),
        updatedAt: serverUpdatedAt,
        isArchived: serverCard['is_archived'] ?? false,
        isFavorite: serverCard['is_favorite'] ?? false,
        isAutoDebitEnabled: serverCard['is_auto_debit_enabled'] ?? false,
        benefitSummary: serverCard['benefit_summary'],
        dueGracePeriodDays: serverCard['due_grace_period_days'] ?? 20,
        syncPending: false,
      );

      await cardBox.put(card.id, card);
    }

    /*
     * Delete local cards missing from server (deleted on another device).
     */
    final serverCardIds = serverCards.map((card) => card['id']).toSet();

    final localCardsToDelete =
        cardBox.values
            .where(
              (card) =>
                  !card.syncPending &&
                  card.userId == userId &&
                  !serverCardIds.contains(card.id),
            )
            .map((card) => card.id)
            .toList();

    await cardBox.deleteAll(localCardsToDelete);

    /*
     * Push pending cards.
     */
    final pendingCards =
        cardBox.values
            .where((card) => card.userId == userId && card.syncPending)
            .toList();

    for (final localCard in pendingCards) {
      final pushedAt = localCard.updatedAt;
      try {
        await supabase.from('cards').upsert({
          'id': localCard.id,
          'user_id': localCard.userId,
          'name': localCard.name,
          'bank_id': localCard.bankId,
          'last_4_digits': localCard.last4Digits,
          'billing_date': formatCalendarDate(localCard.billingDate),
          'due_date': formatCalendarDate(localCard.dueDate),
          'card_type': localCard.cardType.name,
          'credit_limit': localCard.creditLimit,
          'current_utilization': localCard.currentUtilization,
          'created_at': localCard.createdAt.toUtc().toIso8601String(),
          'updated_at': pushedAt.toUtc().toIso8601String(),
          'is_archived': localCard.isArchived,
          'is_favorite': localCard.isFavorite,
          'is_auto_debit_enabled': localCard.isAutoDebitEnabled,
          'due_grace_period_days': localCard.dueGracePeriodDays,
        });

        final current = cardBox.get(localCard.id);
        if (current != null &&
            _unchangedSincePush(current.updatedAt, pushedAt)) {
          await cardBox.put(
            current.id,
            current.copyWith(syncPending: false, updatedAt: pushedAt),
          );
        }
      } catch (e) {
        errors.add('card ${localCard.id}: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Payments
  // ---------------------------------------------------------------------------

  /// Earlier app versions pushed payment due dates as UTC instants, so in
  /// IST a 2 Jan due date was stored as 1 Jan. The card holds the right day,
  /// so an unpaid payment exactly one day before its card's due date is
  /// corrected and queued to be pushed back.
  Future<void> _repairShiftedPaymentDueDates(String userId) async {
    for (final payment in paymentBox.values.toList()) {
      if (payment.userId != userId || payment.isPaid) continue;
      final card = cardBox.get(payment.cardId);
      if (card == null) continue;
      final gap = card.dueDate.differenceInDaysCeil(payment.dueDate);
      if (gap != 1) continue;
      await paymentBox.put(
        payment.id,
        payment.copyWith(dueDate: card.dueDate.calendarDate, syncPending: true),
      );
    }
  }

  Future<void> _syncPayments(String userId, List<String> errors) async {
    final serverPayments = await supabase
        .from('payments')
        .select()
        .eq('user_id', userId);

    final pendingDeletes = _pendingDeleteIds();

    for (final serverPayment in serverPayments) {
      final id = serverPayment['id'] as String;
      if (pendingDeletes.contains(id)) continue;

      final localPayment = paymentBox.get(id);
      final serverUpdatedAt = DateTime.parse(serverPayment['updated_at']);

      if (localPayment != null &&
          (localPayment.syncPending ||
              localPayment.updatedAt.isAtSameMomentAs(serverUpdatedAt))) {
        continue;
      }

      final payment = PaymentModel(
        id: id,
        userId: serverPayment['user_id'],
        cardId: serverPayment['card_id'],
        dueAmount: (serverPayment['due_amount'] as num?)?.toDouble() ?? 0.0,
        paymentDate:
            serverPayment['payment_date'] != null
                ? DateTime.parse(serverPayment['payment_date'])
                : null,
        isPaid: serverPayment['is_paid'] ?? false,
        createdAt: DateTime.parse(serverPayment['created_at']),
        updatedAt: serverUpdatedAt,
        minimumDueAmount:
            (serverPayment['minimum_due_amount'] as num?)?.toDouble(),
        paidAmount: (serverPayment['paid_amount'] as num?)?.toDouble() ?? 0.0,
        dueDate: parseCalendarDate(serverPayment['due_date']),
        statementAmount:
            (serverPayment['statement_amount'] as num?)?.toDouble(),
        syncPending: false,
      );

      await paymentBox.put(payment.id, payment);
    }

    await _repairShiftedPaymentDueDates(userId);

    /*
     * Delete local payments missing from server.
     */
    final serverPaymentIds =
        serverPayments.map((payment) => payment['id']).toSet();

    final localPaymentsToDelete =
        paymentBox.values
            .where(
              (payment) =>
                  !payment.syncPending &&
                  payment.userId == userId &&
                  !serverPaymentIds.contains(payment.id),
            )
            .map((payment) => payment.id)
            .toList();

    await paymentBox.deleteAll(localPaymentsToDelete);

    /*
     * Push pending payments.
     */
    final pendingPayments =
        paymentBox.values
            .where((payment) => payment.userId == userId && payment.syncPending)
            .toList();

    for (final localPayment in pendingPayments) {
      final pushedAt = localPayment.updatedAt;
      try {
        await supabase.from('payments').upsert({
          'id': localPayment.id,
          'user_id': localPayment.userId,
          'card_id': localPayment.cardId,
          'due_amount': localPayment.dueAmount,
          'payment_date': localPayment.paymentDate?.toUtc().toIso8601String(),
          'is_paid': localPayment.isPaid,
          'created_at': localPayment.createdAt.toUtc().toIso8601String(),
          'updated_at': pushedAt.toUtc().toIso8601String(),
          'minimum_due_amount': localPayment.minimumDueAmount,
          'paid_amount': localPayment.paidAmount,
          'due_date': formatCalendarDate(localPayment.dueDate),
          'statement_amount': localPayment.statementAmount,
        });

        final current = paymentBox.get(localPayment.id);
        if (current != null &&
            _unchangedSincePush(current.updatedAt, pushedAt)) {
          await paymentBox.put(
            current.id,
            current.copyWith(syncPending: false, updatedAt: pushedAt),
          );
        }
      } catch (e) {
        errors.add('payment ${localPayment.id}: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Card summaries
  // ---------------------------------------------------------------------------

  Future<void> _syncCardSummaries(String userId, List<String> errors) async {
    final cardIds =
        cardBox.values
            .where((card) => card.userId == userId)
            .map((card) => card.id)
            .toList();

    /*
     * Don't issue an IN query with an empty list.
     */
    final List<dynamic> serverCardSummaries =
        cardIds.isEmpty
            ? []
            : await supabase
                .from('credit_card_summaries')
                .select()
                .inFilter('card_id', cardIds);

    /*
     * Delete local summaries that no longer exist.
     */
    final serverSummaryIds =
        serverCardSummaries.map((summary) => summary['id']).toSet();

    final localSummariesToDelete =
        cardSummaryBox.values
            .where(
              (summary) =>
                  !summary.syncPending &&
                  !serverSummaryIds.contains(summary.id),
            )
            .map((summary) => summary.id)
            .toList();

    await cardSummaryBox.deleteAll(localSummariesToDelete);

    /*
     * Pull summaries.
     */
    for (final serverCardSummary in serverCardSummaries) {
      final localCardSummary = cardSummaryBox.get(serverCardSummary['id']);
      final serverUpdatedAt = DateTime.parse(serverCardSummary['updated_at']);

      if (localCardSummary != null &&
          (localCardSummary.syncPending ||
              localCardSummary.updatedAt.isAtSameMomentAs(serverUpdatedAt))) {
        continue;
      }

      final cardSummary = CreditCardSummaryModel(
        id: serverCardSummary['id'],
        cardId: serverCardSummary['card_id'],
        markdownSummary: serverCardSummary['markdown_summary'],
        createdAt: DateTime.parse(serverCardSummary['created_at']),
        updatedAt: serverUpdatedAt,
        status: serverCardSummary['status'],
        userLiked: serverCardSummary['user_liked'] ?? false,
        userDisliked: serverCardSummary['user_disliked'] ?? false,
        feedbackAt:
            serverCardSummary['feedback_at'] != null
                ? DateTime.parse(serverCardSummary['feedback_at'])
                : null,
        syncPending: false,
      );

      await cardSummaryBox.put(cardSummary.id, cardSummary);
    }

    /*
     * Push pending summaries (feedback).
     */
    final pendingSummaries =
        cardSummaryBox.values.where((summary) => summary.syncPending).toList();

    for (final localSummary in pendingSummaries) {
      final pushedAt = localSummary.updatedAt;
      try {
        await supabase
            .from('credit_card_summaries')
            .update({
              'user_liked': localSummary.userLiked,
              'user_disliked': localSummary.userDisliked,
              'feedback_at': localSummary.feedbackAt?.toUtc().toIso8601String(),
              'updated_at': pushedAt.toUtc().toIso8601String(),
            })
            .eq('id', localSummary.id);

        final current = cardSummaryBox.get(localSummary.id);
        if (current != null &&
            _unchangedSincePush(current.updatedAt, pushedAt)) {
          await cardSummaryBox.put(
            current.id,
            current.copyWith(syncPending: false),
          );
        }
      } catch (e) {
        errors.add('summary ${localSummary.id}: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------------

  Future<void> _prepareSettingsForUser(String userId) async {
    if (settingsBox.isEmpty) {
      return;
    }

    final currentSettings = settingsBox.values.first;

    if (!currentSettings.isDefaultSetting && currentSettings.userId == userId) {
      return;
    }

    /*
     * Changing local ownership, not modifying settings, so syncPending stays
     * false. If the server has settings, _syncSettings() replaces these.
     */
    final newSettings = currentSettings.copyWith(
      userId: userId,
      syncPending: false,
      updatedAt: currentSettings.updatedAt,
    );

    await settingsBox.put(defaultSettingId, newSettings);
  }

  Future<void> _syncSettings(String userId) async {
    final serverSettings = await supabase
        .from('settings')
        .select()
        .eq('user_id', userId)
        .order('updated_at', ascending: false)
        .limit(1);

    final SettingsModel? localSetting =
        settingsBox.isNotEmpty ? settingsBox.values.first : null;

    final localBelongsToUser =
        localSetting != null &&
        !localSetting.isDefaultSetting &&
        localSetting.userId == userId;

    if (serverSettings.isNotEmpty) {
      final serverSetting = serverSettings.first;
      final serverUpdatedAt = DateTime.parse(serverSetting['updated_at']);

      final shouldPullServer =
          !localBelongsToUser ||
          (!localSetting.syncPending &&
              !localSetting.updatedAt.isAtSameMomentAs(serverUpdatedAt));

      if (shouldPullServer) {
        final setting = _settingsFromServer(serverSetting, localSetting);
        await settingsBox.put(defaultSettingId, setting);
        return;
      }
    }

    if (!localBelongsToUser) {
      return;
    }

    // First sign-in for this account: create the server row from the
    // local configuration.
    if (localSetting.syncPending || serverSettings.isEmpty) {
      await _pushSettings(localSetting, rowExists: serverSettings.isNotEmpty);
    }
  }

  SettingsModel _settingsFromServer(
    Map<String, dynamic> serverSetting,
    SettingsModel? localSetting,
  ) {
    final timeArray = serverSetting['reminder_time'].toString().split(':');

    /*
     * Server stores reminder time as UTC.
     */
    final now = DateTime.now();
    final localDateTime =
        DateTime.utc(
          now.year,
          now.month,
          now.day,
          int.parse(timeArray[0]),
          int.parse(timeArray[1]),
        ).toLocal();

    return SettingsModel(
      userId: serverSetting['user_id'],
      language: Language.values.firstWhere(
        (e) => e.name == serverSetting['language'],
        orElse: () => Language.English,
      ),
      currency: Currency.values.firstWhere(
        (e) => e.name == serverSetting['currency'],
        orElse: () => Currency.INR,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (e) => e.name == serverSetting['theme_mode'],
        orElse: () => ThemeMode.system,
      ),
      notificationsEnabled: serverSetting['notifications_enabled'] ?? true,
      reminderTime: TimeOfDay(
        hour: localDateTime.hour,
        minute: localDateTime.minute,
      ),
      syncSettings: serverSetting['sync_settings'] ?? true,
      createdAt: DateTime.parse(serverSetting['created_at']),
      updatedAt: DateTime.parse(serverSetting['updated_at']),
      syncPending: false,
      utilizationAlertThreshold:
          serverSetting['utilization_alert_threshold'] ?? 30,
      // Notification scanning is a per-device permission and is not stored
      // on the server; keep this device's choice instead of resetting it on
      // every pull.
      notificationScanningEnabled:
          localSetting?.notificationScanningEnabled ?? false,
      notificationAutoMarkPaid: localSetting?.notificationAutoMarkPaid ?? true,
    );
  }

  Future<void> _pushSettings(
    SettingsModel localSetting, {
    required bool rowExists,
  }) async {
    final now = DateTime.now();
    final pushedAt = localSetting.updatedAt;

    /*
     * Convert local reminder time to UTC.
     */
    final utcDateTime =
        DateTime(
          now.year,
          now.month,
          now.day,
          localSetting.reminderTime.hour,
          localSetting.reminderTime.minute,
        ).toUtc();

    final utcReminderTime =
        '${utcDateTime.hour.toString().padLeft(2, '0')}:'
        '${utcDateTime.minute.toString().padLeft(2, '0')}';

    final data = {
      'user_id': localSetting.userId,
      'language': localSetting.language.name,
      'currency': localSetting.currency.name,
      'theme_mode': localSetting.themeMode.name,
      'notifications_enabled': localSetting.notificationsEnabled,
      'reminder_time': utcReminderTime,
      'sync_settings': localSetting.syncSettings,
      'utilization_alert_threshold': localSetting.utilizationAlertThreshold,
      'created_at': localSetting.createdAt.toUtc().toIso8601String(),
      'updated_at': pushedAt.toUtc().toIso8601String(),
    };

    // The settings row is keyed by user_id, not by an `id` we know locally,
    // so a plain upsert inserted duplicate rows (or failed) on every push.
    if (rowExists) {
      await supabase
          .from('settings')
          .update(data)
          .eq('user_id', localSetting.userId);
    } else {
      await supabase.from('settings').insert(data);
    }

    final current = settingsBox.get(defaultSettingId);
    if (current != null &&
        current.userId == localSetting.userId &&
        _unchangedSincePush(current.updatedAt, pushedAt)) {
      await settingsBox.put(
        defaultSettingId,
        current.copyWith(syncPending: false, updatedAt: pushedAt),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Demo data
  // ---------------------------------------------------------------------------

  Future<void> _seedDemoData(String userId) async {
    final now = DateTime.now();

    /*
     * -------------------------------------------------------------------------
     * Card 1: HDFC Millennia
     * -------------------------------------------------------------------------
     */
    final card1BillingDate = DateTime(now.year, now.month, 10);

    final card1DueDate = card1BillingDate.add(const Duration(days: 20));

    final hdfcCardId = const Uuid().v4();

    final card1 = CreditCardModel(
      id: hdfcCardId,
      userId: userId,
      name: 'Millennia',
      bankId: '66fd4a8d-6dcd-482b-baea-26f1d6ab4b97',
      last4Digits: '4321',
      billingDate: card1BillingDate,
      dueDate: card1DueDate,
      cardType: CardType.Visa,
      creditLimit: 150000.0,
      currentUtilization: 12500.0,
      isFavorite: true,
      syncPending: false,
    );

    await cardBox.put(card1.id, card1);

    /*
     * -------------------------------------------------------------------------
     * Card 2: SBI SimplyClick
     * -------------------------------------------------------------------------
     */
    final card2BillingDate = DateTime(now.year, now.month, 15);

    final card2DueDate = card2BillingDate.add(const Duration(days: 20));

    final sbiCardId = const Uuid().v4();

    final card2 = CreditCardModel(
      id: sbiCardId,
      userId: userId,
      name: 'SimplyClick',
      bankId: 'fddafe1f-9315-46cf-9785-16abe47d5e52',
      last4Digits: '9876',
      billingDate: card2BillingDate,
      dueDate: card2DueDate,
      cardType: CardType.MasterCard,
      creditLimit: 100000.0,
      currentUtilization: 8400.0,
      isFavorite: false,
      syncPending: false,
    );

    await cardBox.put(card2.id, card2);

    /*
     * -------------------------------------------------------------------------
     * Card 3: ICICI Amazon Pay
     * -------------------------------------------------------------------------
     */
    final card3BillingDate = DateTime(now.year, now.month, 20);

    final card3DueDate = card3BillingDate.add(const Duration(days: 20));

    final iciciCardId = const Uuid().v4();

    final card3 = CreditCardModel(
      id: iciciCardId,
      userId: userId,
      name: 'Amazon Pay',
      bankId: '127e2473-92dd-4ea3-9322-37dc2199781c',
      last4Digits: '5544',
      billingDate: card3BillingDate,
      dueDate: card3DueDate,
      cardType: CardType.Visa,
      creditLimit: 250000.0,
      currentUtilization: 0.0,
      isFavorite: false,
      syncPending: false,
    );

    await cardBox.put(card3.id, card3);

    /*
     * -------------------------------------------------------------------------
     * HDFC Payment History
     * -------------------------------------------------------------------------
     */
    for (int i = 5; i >= 0; i--) {
      final billDate = DateTime(now.year, now.month - i, 10);

      final dueDate = billDate.add(const Duration(days: 20));

      final isCurrentMonth = i == 0;

      final dueAmount = isCurrentMonth ? 12500.0 : 10000.0 + (i * 2500.0);

      final payment = PaymentModel(
        id: const Uuid().v4(),
        userId: userId,
        cardId: card1.id,
        dueAmount: isCurrentMonth ? dueAmount : 0.0,
        statementAmount: dueAmount,
        paidAmount: isCurrentMonth ? 0.0 : dueAmount,
        minimumDueAmount: dueAmount * 0.05,
        isPaid: !isCurrentMonth,
        paymentDate:
            isCurrentMonth ? null : billDate.add(const Duration(days: 15)),
        dueDate: dueDate,
        syncPending: false,
      );

      await paymentBox.put(payment.id, payment);
    }

    /*
     * -------------------------------------------------------------------------
     * SBI Payment History
     * -------------------------------------------------------------------------
     */
    for (int i = 5; i >= 0; i--) {
      final billDate = DateTime(now.year, now.month - i, 15);

      final dueDate = billDate.add(const Duration(days: 20));

      final isCurrentMonth = i == 0;

      final dueAmount = isCurrentMonth ? 8400.0 : 6000.0 + (i * 1200.0);

      final payment = PaymentModel(
        id: const Uuid().v4(),
        userId: userId,
        cardId: card2.id,
        dueAmount: isCurrentMonth ? dueAmount : 0.0,
        statementAmount: dueAmount,
        paidAmount: isCurrentMonth ? 0.0 : dueAmount,
        minimumDueAmount: dueAmount * 0.05,
        isPaid: !isCurrentMonth,
        paymentDate:
            isCurrentMonth ? null : billDate.add(const Duration(days: 15)),
        dueDate: dueDate,
        syncPending: false,
      );

      await paymentBox.put(payment.id, payment);
    }

    /*
     * -------------------------------------------------------------------------
     * ICICI Payment History
     * -------------------------------------------------------------------------
     */
    for (int i = 5; i >= 0; i--) {
      final billDate = DateTime(now.year, now.month - i, 20);

      final dueDate = billDate.add(const Duration(days: 20));

      final dueAmount = 15000.0 + (i * 3000.0);

      final payment = PaymentModel(
        id: const Uuid().v4(),
        userId: userId,
        cardId: card3.id,
        dueAmount: 0.0,
        statementAmount: dueAmount,
        paidAmount: dueAmount,
        minimumDueAmount: dueAmount * 0.05,
        isPaid: true,
        paymentDate: billDate.add(const Duration(days: 12)),
        dueDate: dueDate,
        syncPending: false,
      );

      await paymentBox.put(payment.id, payment);
    }

    /*
     * Demo card summaries are intentionally disabled.
     *
     * They can be enabled later if the application wants to
     * demonstrate the AI-generated card summaries.
     */
  }
}
