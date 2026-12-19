import 'package:hive_flutter/hive_flutter.dart';

import '../models/detected_message_model.dart';

/// Hive box for bill detection.
class BillDetectionStorage {
  static Box<DetectedMessageModel>? _messages;

  /// Boxes from earlier implementations (templates, learned formats), removed
  /// on upgrade. Type id 36 is retired.
  static const _legacyBoxes = [
    'notification_templates',
    'raw_notifications',
    'notification_logs',
    'learned_formats',
  ];

  static Box<DetectedMessageModel> get messages {
    final box = _messages;
    if (box == null || !box.isOpen) {
      throw Exception('BillDetectionStorage: messages box not initialized.');
    }
    return box;
  }

  static Future<void> initHive() async {
    if (!Hive.isAdapterRegistered(35)) {
      Hive.registerAdapter(DetectedMessageModelAdapter());
    }
    _messages = await Hive.openBox<DetectedMessageModel>('detected_messages');
    await _deleteLegacyBoxes();
  }

  /// Wipes detected messages (used on sign-out: they come from the
  /// signed-in user's bank messages).
  static Future<void> clearAll() async {
    await _messages?.clear();
  }

  static Future<void> _deleteLegacyBoxes() async {
    for (final name in _legacyBoxes) {
      try {
        if (await Hive.boxExists(name)) {
          await Hive.deleteBoxFromDisk(name);
        }
      } catch (_) {
        // Legacy data is disposable; never block startup on it.
      }
    }
  }
}
