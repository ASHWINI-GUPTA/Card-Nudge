import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:card_nudge/data/enums/card_type.dart';
import 'package:card_nudge/data/enums/entities.dart';
import 'package:card_nudge/data/hive/models/bank_model.dart';
import 'package:card_nudge/data/hive/models/credit_card_model.dart';
import 'package:card_nudge/data/hive/models/delete_queue_entry.dart';
import 'package:card_nudge/data/hive/models/payment_model.dart';
import 'package:card_nudge/data/hive/models/settings_model.dart';
import 'package:card_nudge/data/hive/storage/bank_storage.dart';
import 'package:card_nudge/data/hive/storage/credit_card_storage.dart';
import 'package:card_nudge/data/hive/storage/credit_card_summary_storage.dart';
import 'package:card_nudge/data/hive/storage/delete_queue_entry_storage.dart';
import 'package:card_nudge/data/hive/storage/payment_storage.dart';
import 'package:card_nudge/data/hive/storage/setting_storage.dart';
import 'package:card_nudge/services/sync_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockConnectivity extends Mock implements Connectivity {}

const userId = 'user-1';
const otherUserId = 'user-2';
const bankId = '66fd4a8d-6dcd-482b-baea-26f1d6ab4b97';

/// In-memory PostgREST stand-in. Serves `/rest/v1/<table>` for GET (select),
/// POST (insert / upsert), PATCH (update) and DELETE with `eq.` / `in.`
/// filters — enough for everything [SyncService] sends.
class FakeBackend {
  final tables = <String, List<Map<String, dynamic>>>{};
  final log = <String>[];

  /// Return true to make that request fail with HTTP 500.
  bool Function(String method, String table, Object? body)? failWhen;

  /// Runs while a request is "on the wire", before it is applied.
  Future<void> Function(String method, String table, Object? body)? onRequest;

  int _activeSelects = 0;
  int maxConcurrentSelects = 0;

  late final http.Client client = MockClient((request) async {
    // postgrest reads response.request, which MockClient leaves null.
    final response = await _handle(request);
    return http.Response(
      response.body,
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  });

  List<Map<String, dynamic>> table(String name) =>
      tables.putIfAbsent(name, () => []);

  int count(String method, String table) =>
      log.where((entry) => entry == '$method $table').length;

  Future<http.Response> _handle(http.Request request) async {
    final segments = request.url.pathSegments;
    final restIndex = segments.indexOf('rest');
    if (restIndex == -1) {
      return http.Response('{}', 404);
    }
    final name = segments[restIndex + 2];
    final method = request.method;
    final Object? body =
        request.body.isEmpty ? null : jsonDecode(request.body) as Object?;

    log.add('$method $name');

    if (method == 'GET') {
      _activeSelects++;
      if (_activeSelects > maxConcurrentSelects) {
        maxConcurrentSelects = _activeSelects;
      }
    }

    try {
      // Let concurrent callers interleave, like a real network would.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await onRequest?.call(method, name, body);

      if (failWhen?.call(method, name, body) ?? false) {
        return http.Response(
          jsonEncode({'message': 'boom', 'code': '500'}),
          500,
          headers: {'content-type': 'application/json'},
        );
      }

      final filters = Map.of(request.url.queryParameters)
        ..remove('select')
        ..remove('order')
        ..remove('limit')
        ..remove('on_conflict');
      bool matches(Map<String, dynamic> row) =>
          filters.entries.every((filter) => _match(row[filter.key], filter.value));

      final rows = table(name);
      switch (method) {
        case 'GET':
          return http.Response(
            jsonEncode(rows.where(matches).toList()),
            200,
            headers: {'content-type': 'application/json'},
          );
        case 'POST':
          final incoming = body is List ? body : [body];
          for (final raw in incoming) {
            final row = Map<String, dynamic>.from(raw as Map);
            final index =
                row['id'] == null
                    ? -1
                    : rows.indexWhere((r) => r['id'] == row['id']);
            if (index >= 0) {
              rows[index] = {...rows[index], ...row};
            } else {
              rows.add(row);
            }
          }
          return http.Response('', 201);
        case 'PATCH':
          for (var i = 0; i < rows.length; i++) {
            if (matches(rows[i])) {
              rows[i] = {...rows[i], ...(body as Map<String, dynamic>)};
            }
          }
          return http.Response('', 204);
        case 'DELETE':
          rows.removeWhere(matches);
          return http.Response('', 204);
      }
      return http.Response('', 405);
    } finally {
      if (method == 'GET') _activeSelects--;
    }
  }

  static bool _match(Object? value, String filter) {
    if (filter.startsWith('eq.')) {
      return value?.toString() == filter.substring(3);
    }
    if (filter.startsWith('in.(') && filter.endsWith(')')) {
      final options =
          filter
              .substring(4, filter.length - 1)
              .split(',')
              .map((v) => v.replaceAll('"', ''))
              .toSet();
      return options.contains(value?.toString());
    }
    throw UnsupportedError('Filter not supported by FakeBackend: $filter');
  }
}

String _fakeJwt(String sub) {
  String part(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final exp =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': sub, 'exp': exp, 'role': 'authenticated'})}.sig';
}

Map<String, dynamic> serverCard({
  required String id,
  String name = 'Server name',
  required DateTime updatedAt,
  String user = userId,
}) => {
  'id': id,
  'user_id': user,
  'name': name,
  'bank_id': bankId,
  'last_4_digits': '1111',
  'billing_date': DateTime.utc(2026, 11, 10).toIso8601String(),
  'due_date': DateTime.utc(2026, 11, 30).toIso8601String(),
  'card_type': CardType.Visa.name,
  'credit_limit': 100000,
  'current_utilization': 0,
  'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
  'updated_at': updatedAt.toUtc().toIso8601String(),
  'is_archived': false,
  'is_favorite': false,
  'is_auto_debit_enabled': false,
  'due_grace_period_days': 20,
};

CreditCardModel localCard({
  required String id,
  String name = 'Local name',
  required DateTime updatedAt,
  bool syncPending = false,
  String user = userId,
}) => CreditCardModel(
  id: id,
  userId: user,
  name: name,
  bankId: bankId,
  last4Digits: '1111',
  billingDate: DateTime.utc(2026, 11, 10),
  dueDate: DateTime.utc(2026, 11, 30),
  cardType: CardType.Visa,
  creditLimit: 100000,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: updatedAt,
  syncPending: syncPending,
);

PaymentModel localPayment({
  required String id,
  required String cardId,
  bool syncPending = true,
  String user = userId,
}) => PaymentModel(
  id: id,
  userId: user,
  cardId: cardId,
  dueAmount: 5000,
  dueDate: DateTime.utc(2026, 11, 30),
  syncPending: syncPending,
);

void main() {
  late Directory tempDir;
  late FakeBackend backend;
  late SupabaseClient supabase;
  late MockConnectivity connectivity;
  late SyncService service;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('sync_service_test_');
    Hive.init(tempDir.path);
    await BankStorage.initHive();
    await CreditCardStorage.initHive();
    await CreditCardSummaryStorage.initHive();
    await PaymentStorage.initHive();
    await SettingStorage.initHive();
    await DeleteQueueEntryStorage.initHive();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> signIn(String id) async {
    await supabase.auth.setInitialSession(
      jsonEncode({
        'access_token': _fakeJwt(id),
        'token_type': 'bearer',
        'refresh_token': 'refresh',
        'user': {
          'id': id,
          'aud': 'authenticated',
          'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
          'app_metadata': <String, dynamic>{},
        },
      }),
    );
  }

  Future<void> setLocalSettings(SettingsModel settings) =>
      SettingStorage.getBox().put(SyncService.defaultSettingId, settings);

  setUp(() async {
    await BankStorage.getBox().clear();
    await CreditCardStorage.getBox().clear();
    await CreditCardSummaryStorage.getBox().clear();
    await PaymentStorage.getBox().clear();
    await DeleteQueueEntryStorage.getBox().clear();
    await SettingStorage.getBox().clear();

    backend = FakeBackend();
    supabase = SupabaseClient(
      'http://localhost:54321',
      'anon-key',
      httpClient: backend.client,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    connectivity = MockConnectivity();
    when(
      () => connectivity.checkConnectivity(),
    ).thenAnswer((_) async => [ConnectivityResult.wifi]);

    service = SyncService(
      supabase: supabase,
      bankBox: BankStorage.getBox(),
      cardBox: CreditCardStorage.getBox(),
      cardSummaryBox: CreditCardSummaryStorage.getBox(),
      paymentBox: PaymentStorage.getBox(),
      settingsBox: SettingStorage.getBox(),
      connectivity: connectivity,
      deleteQueueBox: DeleteQueueEntryStorage.getBox(),
    );

    await signIn(userId);
    await setLocalSettings(
      SettingsModel(userId: userId, updatedAt: DateTime.utc(2026, 1, 1)),
    );
    // Server already has this user's settings row.
    backend.table('settings').add({
      'user_id': userId,
      'language': 'English',
      'currency': 'INR',
      'theme_mode': 'system',
      'notifications_enabled': true,
      'reminder_time': '04:30',
      'sync_settings': true,
      'utilization_alert_threshold': 30,
      'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
      'updated_at': DateTime.utc(2026, 1, 1).toIso8601String(),
    });
  });

  tearDown(() async {
    await supabase.dispose();
  });

  group('pulling changes made on another device', () {
    test(
      'applies a server edit even when its timestamp is older than the local '
      'copy (clock skew / re-stamped local record)',
      () async {
        // Local copy looks "newer" — the old isAfter() check skipped this.
        await CreditCardStorage.getBox().put(
          'c1',
          localCard(id: 'c1', updatedAt: DateTime.utc(2026, 6, 1)),
        );
        backend.table('cards').add(
          serverCard(
            id: 'c1',
            name: 'Renamed on phone B',
            updatedAt: DateTime.utc(2026, 5, 1),
          ),
        );

        await service.syncData();

        final card = CreditCardStorage.getBox().get('c1')!;
        expect(card.name, 'Renamed on phone B');
        expect(card.syncPending, isFalse);
        expect(card.updatedAt, DateTime.utc(2026, 5, 1));
      },
    );

    test('adds cards created elsewhere and removes cards deleted elsewhere',
        () async {
      await CreditCardStorage.getBox().put(
        'gone',
        localCard(id: 'gone', updatedAt: DateTime.utc(2026, 1, 1)),
      );
      backend.table('cards').add(
        serverCard(id: 'new', updatedAt: DateTime.utc(2026, 2, 1)),
      );

      await service.syncData();

      final box = CreditCardStorage.getBox();
      expect(box.containsKey('new'), isTrue);
      expect(box.containsKey('gone'), isFalse);
    });

    test('does not overwrite a local edit that has not been pushed yet',
        () async {
      await CreditCardStorage.getBox().put(
        'c1',
        localCard(
          id: 'c1',
          name: 'Edited offline',
          updatedAt: DateTime.utc(2026, 3, 1),
          syncPending: true,
        ),
      );
      backend.table('cards').add(
        serverCard(id: 'c1', updatedAt: DateTime.utc(2026, 4, 1)),
      );

      await service.syncData();

      expect(CreditCardStorage.getBox().get('c1')!.name, 'Edited offline');
      expect(backend.table('cards').single['name'], 'Edited offline');
    });

    test('keeps device-only notification settings when pulling settings',
        () async {
      await setLocalSettings(
        SettingsModel(
          userId: userId,
          updatedAt: DateTime.utc(2026, 1, 1),
          notificationScanningEnabled: true,
          notificationAutoMarkPaid: false,
        ),
      );
      backend.table('settings').single
        ..['theme_mode'] = 'dark'
        ..['updated_at'] = DateTime.utc(2026, 2, 1).toIso8601String();

      await service.syncData();

      final settings = SettingStorage.getBox().get(SyncService.defaultSettingId)!;
      expect(settings.themeMode.name, 'dark');
      expect(settings.notificationScanningEnabled, isTrue);
      expect(settings.notificationAutoMarkPaid, isFalse);
    });
  });

  group('pushing local changes', () {
    test(
      'pushes a pending card and clears syncPending without re-stamping it',
      () async {
        final editedAt = DateTime.utc(2026, 7, 1, 12, 30);
        await CreditCardStorage.getBox().put(
          'c1',
          localCard(
            id: 'c1',
            name: 'New card',
            updatedAt: editedAt,
            syncPending: true,
          ),
        );

        await service.syncData();

        final pushed = backend.table('cards').single;
        expect(pushed['name'], 'New card');
        expect(DateTime.parse(pushed['updated_at']), editedAt);

        final card = CreditCardStorage.getBox().get('c1')!;
        expect(card.syncPending, isFalse);
        expect(card.updatedAt, editedAt);

        // A second sync must not touch the record again.
        backend.log.clear();
        await service.syncData();
        expect(backend.count('POST', 'cards'), 0);
        expect(CreditCardStorage.getBox().get('c1')!.updatedAt, editedAt);
      },
    );

    test('an edit made while its push is in flight stays pending', () async {
      final box = CreditCardStorage.getBox();
      await box.put(
        'c1',
        localCard(
          id: 'c1',
          name: 'First edit',
          updatedAt: DateTime.utc(2026, 7, 1),
          syncPending: true,
        ),
      );

      var edited = false;
      backend.onRequest = (method, table, body) async {
        if (method == 'POST' && table == 'cards' && !edited) {
          edited = true;
          await box.put('c1', box.get('c1')!.copyWith(name: 'Second edit'));
        }
      };

      await service.syncData();

      final card = box.get('c1')!;
      expect(card.name, 'Second edit');
      expect(card.syncPending, isTrue, reason: 'second edit not pushed yet');

      await service.syncData();
      expect(backend.table('cards').single['name'], 'Second edit');
      expect(box.get('c1')!.syncPending, isFalse);
    });

    test('one failing record does not stop the others from syncing', () async {
      await CreditCardStorage.getBox().put(
        'bad',
        localCard(id: 'bad', updatedAt: DateTime.utc(2026, 7, 1), syncPending: true),
      );
      await CreditCardStorage.getBox().put(
        'good',
        localCard(id: 'good', updatedAt: DateTime.utc(2026, 7, 1), syncPending: true),
      );
      await PaymentStorage.getBox().put(
        'p1',
        localPayment(id: 'p1', cardId: 'good'),
      );
      backend.failWhen =
          (method, table, body) =>
              method == 'POST' &&
              table == 'cards' &&
              (body is Map ? body['id'] : (body as List).first['id']) == 'bad';

      await expectLater(service.syncData(), throwsA(isA<SyncException>()));

      expect(backend.table('cards').map((c) => c['id']), ['good']);
      expect(backend.table('payments').map((p) => p['id']), ['p1']);
      expect(CreditCardStorage.getBox().get('bad')!.syncPending, isTrue);
      expect(CreditCardStorage.getBox().get('good')!.syncPending, isFalse);
      expect(service.syncState, SyncState.error);
    });

    test('settings push updates the existing row instead of inserting',
        () async {
      await setLocalSettings(
        SettingsModel(
          userId: userId,
          updatedAt: DateTime.utc(2026, 3, 1),
          syncPending: true,
        ).copyWith(updatedAt: DateTime.utc(2026, 3, 1), syncPending: true),
      );

      await service.syncData();

      expect(backend.count('PATCH', 'settings'), 1);
      expect(backend.count('POST', 'settings'), 0);
      expect(backend.table('settings'), hasLength(1));
      expect(
        SettingStorage.getBox().get(SyncService.defaultSettingId)!.syncPending,
        isFalse,
      );
    });

    test('settings are inserted when the account has no row yet', () async {
      backend.table('settings').clear();

      await service.syncData();

      expect(backend.count('POST', 'settings'), 1);
      expect(backend.table('settings').single['user_id'], userId);
    });
  });

  group('deletes', () {
    test('deletes payments before their card', () async {
      final queue = DeleteQueueEntryStorage.getBox();
      await queue.put('c1', DeleteQueueEntry(id: 'c1', entityType: Entities.card));
      await queue.put(
        'p1',
        DeleteQueueEntry(id: 'p1', entityType: Entities.payment),
      );
      backend.table('cards').add(
        serverCard(id: 'c1', updatedAt: DateTime.utc(2026, 1, 1)),
      );

      await service.syncData();

      final deletes = backend.log.where((e) => e.startsWith('DELETE')).toList();
      expect(deletes, ['DELETE payments', 'DELETE cards']);
      expect(queue.isEmpty, isTrue);
      expect(backend.table('cards'), isEmpty);
    });

    test('a queued delete that failed is not pulled back down', () async {
      final queue = DeleteQueueEntryStorage.getBox();
      await queue.put('c1', DeleteQueueEntry(id: 'c1', entityType: Entities.card));
      backend.table('cards').add(
        serverCard(id: 'c1', updatedAt: DateTime.utc(2026, 1, 1)),
      );
      backend.failWhen = (method, table, body) => method == 'DELETE';

      await expectLater(service.syncData(), throwsA(isA<SyncException>()));

      expect(CreditCardStorage.getBox().containsKey('c1'), isFalse);
      expect(queue.containsKey('c1'), isTrue, reason: 'retried next sync');
    });
  });

  group('concurrency', () {
    test('overlapping sync requests never run in parallel', () async {
      await CreditCardStorage.getBox().put(
        'c1',
        localCard(id: 'c1', updatedAt: DateTime.utc(2026, 7, 1), syncPending: true),
      );

      await Future.wait([
        service.syncData(),
        service.syncData(),
        service.syncData(),
      ]);

      expect(backend.maxConcurrentSelects, 1);
      // First run + one coalesced re-run for the requests that arrived late.
      expect(backend.count('GET', 'cards'), 2);
      expect(service.isSyncing, isFalse);
    });

    test('a sync requested mid-run pushes edits made during the run',
        () async {
      final box = CreditCardStorage.getBox();
      var editedDuringRun = false;
      backend.onRequest = (method, table, body) async {
        if (method == 'GET' && table == 'payments' && !editedDuringRun) {
          editedDuringRun = true;
          await box.put(
            'late',
            localCard(
              id: 'late',
              updatedAt: DateTime.utc(2026, 8, 1),
              syncPending: true,
            ),
          );
          // What a provider does right after saving.
          unawaited(service.syncData());
        }
      };

      await service.syncData();

      expect(backend.table('cards').map((c) => c['id']), contains('late'));
      expect(box.get('late')!.syncPending, isFalse);
    });
  });

  group('when not to sync', () {
    test('demo mode never talks to the server', () async {
      await setLocalSettings(SettingsModel(userId: SyncService.demoUserId));
      await CreditCardStorage.getBox().put(
        'd1',
        localCard(
          id: 'd1',
          user: SyncService.demoUserId,
          updatedAt: DateTime.utc(2026, 1, 1),
          syncPending: true,
        ),
      );

      expect(service.isDemoActive, isTrue);
      expect(service.canSync, isFalse);
      await service.syncData();

      expect(backend.log, isEmpty);
      expect(CreditCardStorage.getBox().containsKey('d1'), isTrue);
    });

    test('offline skips the sync without throwing', () async {
      when(
        () => connectivity.checkConnectivity(),
      ).thenAnswer((_) async => [ConnectivityResult.none]);

      expect(await service.isOnline(), isFalse);
      await service.syncData();

      expect(backend.log, isEmpty);
      expect(service.syncState, SyncState.offline);
    });

    test('signed out skips the sync', () async {
      await supabase.auth.signOut();

      expect(service.canSync, isFalse);
      backend.log.clear();
      await service.syncData();

      expect(backend.log.where((e) => e.contains('cards')), isEmpty);
    });
  });

  group('isInitialized', () {
    Future<void> seedDefaultBank() => BankStorage.getBox().put(
      bankId,
      BankModel(
        id: bankId,
        userId: '',
        name: 'HDFC Bank',
        isDefault: true,
        syncPending: false,
      ),
    );

    test('is true for a device set up for this user', () async {
      await seedDefaultBank();
      expect(service.isInitialized(userId), isTrue);
    });

    test('is false when data from another account or demo is present',
        () async {
      await seedDefaultBank();
      await CreditCardStorage.getBox().put(
        'foreign',
        localCard(
          id: 'foreign',
          user: SyncService.demoUserId,
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      expect(service.isInitialized(userId), isFalse);
    });

    test('is false for a different signed-in user', () async {
      await seedDefaultBank();
      expect(service.isInitialized(otherUserId), isFalse);
    });
  });

  group('initialSync', () {
    test('demo: wipes previous data and seeds demo cards locally', () async {
      await CreditCardStorage.getBox().put(
        'real',
        localCard(id: 'real', updatedAt: DateTime.utc(2026, 1, 1)),
      );

      await service.initialSync(SyncService.demoUserId);

      final cards = CreditCardStorage.getBox().values.toList();
      expect(cards, hasLength(3));
      expect(cards.every((c) => c.userId == SyncService.demoUserId), isTrue);
      expect(PaymentStorage.getBox().values, isNotEmpty);
      expect(
        backend.log.where((e) => !e.endsWith('default_banks')),
        isEmpty,
        reason: 'demo only reads the public default bank list',
      );
    });

    test('a partial failure does not block the user on the error screen',
        () async {
      backend.table('cards').add(
        serverCard(id: 'c1', updatedAt: DateTime.utc(2026, 1, 1)),
      );
      backend.failWhen = (method, table, body) => table == 'payments';

      await service.initialSync(userId);

      expect(CreditCardStorage.getBox().containsKey('c1'), isTrue);
      expect(service.syncState, SyncState.error);
    });
  });

  group('billing and due dates', () {
    test('are pushed as calendar days, not shifted UTC instants', () async {
      await CreditCardStorage.getBox().put(
        'c1',
        CreditCardModel(
          id: 'c1',
          userId: userId,
          name: 'Card',
          bankId: bankId,
          last4Digits: '1111',
          billingDate: DateTime(2026, 11, 15),
          dueDate: DateTime(2026, 12, 5),
          cardType: CardType.Visa,
          creditLimit: 1000,
        ),
      );

      await service.syncData();

      final pushed = backend.table('cards').single;
      expect(pushed['billing_date'], '2026-11-15');
      expect(pushed['due_date'], '2026-12-05');
    });

    test('old-format server timestamps are read as the local calendar day',
        () async {
      backend.table('cards').add(
        serverCard(id: 'c1', updatedAt: DateTime.utc(2026, 2, 1))
          // Written by the previous app version: local midnight as UTC.
          ..['billing_date'] = DateTime(2026, 11, 15).toUtc().toIso8601String()
          ..['due_date'] = DateTime(2026, 12, 5).toUtc().toIso8601String(),
      );

      await service.syncData();

      final card = CreditCardStorage.getBox().get('c1')!;
      expect(card.billingDate, DateTime(2026, 11, 15));
      expect(card.dueDate, DateTime(2026, 12, 5));
    });

    test('payment due dates are pushed as calendar days and read back', () async {
      await CreditCardStorage.getBox().put(
        'c1',
        localCard(id: 'c1', updatedAt: DateTime.utc(2026, 2, 1)),
      );
      await PaymentStorage.getBox().put(
        'p1',
        PaymentModel(
          id: 'p1',
          userId: userId,
          cardId: 'c1',
          dueAmount: 100,
          dueDate: DateTime(2026, 12, 15),
        ),
      );

      await service.syncData();

      final pushed = backend.table('payments').single;
      expect(pushed['due_date'], '2026-12-15');

      // Old-format value (local midnight as UTC) is read as the same day.
      pushed['due_date'] = DateTime(2026, 12, 15).toUtc().toIso8601String();
      expect(
        SyncService.parseCalendarDate(pushed['due_date'] as String),
        DateTime(2026, 12, 15),
      );
    });

    test('unpaid payment one day behind its card is repaired and pushed',
        () async {
      await CreditCardStorage.getBox().put(
        'c1',
        CreditCardModel(
          id: 'c1',
          userId: userId,
          name: 'Card',
          bankId: bankId,
          last4Digits: '1111',
          billingDate: DateTime(2026, 12, 12),
          dueDate: DateTime(2027, 1, 2),
          cardType: CardType.Visa,
          creditLimit: 1000,
        ),
      );
      await PaymentStorage.getBox().put(
        'p1',
        PaymentModel(
          id: 'p1',
          userId: userId,
          cardId: 'c1',
          dueAmount: 100,
          dueDate: DateTime(2027, 1, 1),
          syncPending: false,
        ),
      );
      backend.table('payments').add({
        'id': 'p1',
        'user_id': userId,
        'card_id': 'c1',
        'due_amount': 100,
        'is_paid': false,
        'paid_amount': 0,
        'statement_amount': 100,
        'due_date': '2027-01-01',
        'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
        'updated_at': DateTime.utc(2026, 1, 1).toIso8601String(),
      });

      await service.syncData();

      expect(PaymentStorage.getBox().get('p1')!.dueDate, DateTime(2027, 1, 2));
      expect(backend.table('payments').single['due_date'], '2027-01-02');
    });

    test('parseCalendarDate handles every stored format', () {
      expect(SyncService.parseCalendarDate('2026-11-15'), DateTime(2026, 11, 15));
      expect(
        SyncService.parseCalendarDate('2026-11-15T00:00:00+00:00'),
        DateTime(2026, 11, 15),
      );
      expect(
        SyncService.parseCalendarDate(
          DateTime(2026, 11, 15).toUtc().toIso8601String(),
        ),
        DateTime(2026, 11, 15),
      );
      expect(
        SyncService.formatCalendarDate(DateTime(2026, 1, 5).toUtc()),
        '2026-01-05',
      );
    });
  });

  group('leaving demo mode', () {
    test('a real login after demo never keeps demo data', () async {
      // Demo session, then the user signs in for real.
      await service.initialSync(SyncService.demoUserId);
      expect(CreditCardStorage.getBox().values, isNotEmpty);
      await setLocalSettings(
        SettingsModel(userId: userId, updatedAt: DateTime.utc(2026, 1, 1)),
      );
      backend.table('cards').add(
        serverCard(id: 'real', updatedAt: DateTime.utc(2026, 2, 1)),
      );

      // Settings now point at the real user and default banks exist, but
      // demo cards are still on the device: must not count as set up.
      expect(service.isInitialized(userId), isFalse);

      await service.initialSync(userId);

      final cards = CreditCardStorage.getBox().values.toList();
      expect(cards.map((c) => c.id), ['real']);
      expect(
        PaymentStorage.getBox().values.where(
          (p) => p.userId == SyncService.demoUserId,
        ),
        isEmpty,
      );
      expect(service.isDemoActive, isFalse);
    });
  });
}
