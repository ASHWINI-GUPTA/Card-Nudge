import 'dart:io';
import 'package:card_nudge/data/hive/models/detected_message_model.dart';
import 'package:card_nudge/data/hive/models/learned_format_model.dart';
import 'package:card_nudge/data/hive/storage/bill_detection_storage.dart';
import 'package:card_nudge/data/hive/storage/delete_queue_entry_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_test_');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Bill detection & DeleteQueue Hive storage', () {
    test('storages initialize without typeId collision and round-trip', () async {
      await DeleteQueueEntryStorage.initHive(); // typeId 21
      await BillDetectionStorage.initHive(); // typeIds 35, 36

      final msg = DetectedMessageModel(
        id: 'm1',
        packageName: 'com.google.android.apps.messaging',
        sender: 'AX-HDFCBK',
        body: 'HDFC Bank: Your Credit Card XX1234 payment of Rs.15,432.50 is due on 15-Dec-2026.',
        receivedAt: DateTime.utc(2026, 11, 10),
        intent: 'reminder',
        totalAmount: 15432.5,
        dueDate: DateTime.utc(2026, 12, 15),
      );
      await BillDetectionStorage.messages.put(msg.id, msg);
      await BillDetectionStorage.formats.put(
        'axis',
        LearnedFormatModel(bankKey: 'axis', totalAnchor: 'amount due'),
      );

      await Hive.close();
      Hive.init(tempDir.path);
      await BillDetectionStorage.initHive();

      final read = BillDetectionStorage.messages.get('m1');
      expect(read, isNotNull);
      expect(read!.status, DetectionStatus.review);
      expect(read.totalAmount, 15432.5);
      expect(read.dueDate, DateTime.utc(2026, 12, 15));
      expect(BillDetectionStorage.formats.get('axis')!.totalAnchor, 'amount due');
    });

    test('legacy template boxes are deleted on init', () async {
      final legacy = await Hive.openBox('notification_templates');
      await legacy.put('x', 1);
      await legacy.close();
      expect(await Hive.boxExists('notification_templates'), isTrue);

      await BillDetectionStorage.initHive();

      expect(await Hive.boxExists('notification_templates'), isFalse);
    });

    test('clearAll wipes detected messages and learned formats', () async {
      await BillDetectionStorage.initHive();
      await BillDetectionStorage.messages.put(
        'm1',
        DetectedMessageModel(
          id: 'm1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'AX-HDFCBK',
          body: 'HDFC Bank: payment of Rs.100 is due on 15-Dec-2026.',
          receivedAt: DateTime.utc(2026, 11, 10),
          intent: 'reminder',
        ),
      );
      await BillDetectionStorage.formats.put(
        'axis',
        LearnedFormatModel(bankKey: 'axis', totalAnchor: 'amount due'),
      );

      await BillDetectionStorage.clearAll();

      expect(BillDetectionStorage.messages.isEmpty, isTrue);
      expect(BillDetectionStorage.formats.isEmpty, isTrue);
    });
  });
}
