import 'package:flutter/services.dart';

/// A bank message captured by the native NotificationListenerService.
class CapturedMessage {
  final String id;
  final String packageName;
  final String sender;
  final String body;
  final DateTime receivedAt;

  const CapturedMessage({
    required this.id,
    required this.packageName,
    required this.sender,
    required this.body,
    required this.receivedAt,
  });
}

class NotificationListenerChannel {
  static const MethodChannel _channel = MethodChannel(
    'in.fnlsg.card/notification_listener',
  );

  /// Launch action set when the user taps the native "Bill found" notification.
  static const openDetectedBills = 'open_detected_bills';

  static Future<bool> isPermissionGranted() async {
    try {
      return await _channel.invokeMethod<bool>('isPermissionGranted') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system Notification access screen.
  static Future<void> requestPermission() async {
    try {
      await _channel.invokeMethod('requestPermission');
    } catch (_) {}
  }

  static Future<bool> isBatteryOptimizationIgnored() async {
    try {
      return await _channel.invokeMethod<bool>(
            'isBatteryOptimizationIgnored',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestIgnoreBatteryOptimization() async {
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimization');
    } catch (_) {}
  }

  /// Returns buffered messages WITHOUT removing them. Call [ackMessages]
  /// after they are safely stored, so a crash in between loses nothing.
  static Future<List<CapturedMessage>> peekMessages() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'peekBufferedNotifications',
      );
      if (raw == null) return [];
      return raw.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        final ts =
            (map['timestamp'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch;
        return CapturedMessage(
          id: (map['id'] ?? '').toString(),
          packageName: (map['packageName'] ?? '').toString(),
          sender: (map['title'] ?? '').toString(),
          body: (map['body'] ?? '').toString(),
          receivedAt: DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Removes processed messages from the native buffer.
  static Future<void> ackMessages(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod('ackBufferedNotifications', {'ids': ids});
    } catch (_) {}
  }

  /// Drops every buffered message and the "Bill found" notification.
  /// Used on sign-out so the next account never sees them.
  static Future<void> clearBufferedMessages() async {
    try {
      await _channel.invokeMethod('clearBufferedNotifications');
    } catch (_) {}
  }

  /// Returns (and clears) the action the app was launched with, if any.
  static Future<String?> consumeLaunchAction() async {
    try {
      return await _channel.invokeMethod<String>('consumeLaunchAction');
    } catch (_) {
      return null;
    }
  }

  /// Removes the native "Bill found" notification from the shade.
  static Future<void> cancelBillNotification() async {
    try {
      await _channel.invokeMethod('cancelBillNotification');
    } catch (_) {}
  }
}
