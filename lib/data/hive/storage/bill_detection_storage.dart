import 'package:hive_flutter/hive_flutter.dart';

import '../models/detected_message_model.dart';
import '../models/learned_format_model.dart';

/// Hive boxes for bill detection (detected messages + learned formats).
class BillDetectionStorage {
  static Box<DetectedMessageModel>? _messages;
  static Box<LearnedFormatModel>? _formats;

  /// Boxes from the old template-based implementation, removed on upgrade.
  static const _legacyBoxes = [
    'notification_templates',
    'raw_notifications',
    'notification_logs',
  ];

  static Box<DetectedMessageModel> get messages {
    final box = _messages;
    if (box == null || !box.isOpen) {
      throw Exception('BillDetectionStorage: messages box not initialized.');
    }
    return box;
  }

  static Box<LearnedFormatModel> get formats {
    final box = _formats;
    if (box == null || !box.isOpen) {
      throw Exception('BillDetectionStorage: formats box not initialized.');
    }
    return box;
  }

  static Future<void> initHive() async {
    if (!Hive.isAdapterRegistered(35)) {
      Hive.registerAdapter(DetectedMessageModelAdapter());
    }
    if (!Hive.isAdapterRegistered(36)) {
      Hive.registerAdapter(LearnedFormatModelAdapter());
    }
    _messages = await Hive.openBox<DetectedMessageModel>('detected_messages');
    _formats = await Hive.openBox<LearnedFormatModel>('learned_formats');
    await _deleteLegacyBoxes();
  }

  /// Wipes detected messages and learned formats (used on sign-out:
  /// both come from the signed-in user's bank messages).
  static Future<void> clearAll() async {
    await _messages?.clear();
    await _formats?.clear();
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
