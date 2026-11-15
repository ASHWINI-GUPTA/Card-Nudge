import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../data/enums/currency.dart';
import '../../data/enums/language.dart';
import '../../data/hive/models/settings_model.dart';
import '../../data/hive/storage/setting_storage.dart';
import 'sync_provider.dart';
import 'user_provider.dart';

final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsModel>(
  (ref) {
    final user = ref.watch(userProvider);
    final userId = user?.id ?? '00000000-0000-0000-0000-000000000000';
    return SettingsNotifier(userId, ref);
  },
);

class SettingsNotifier extends StateNotifier<SettingsModel> {
  String _userId;
  final Ref _ref;

  final defaultSettingId = '00000000-0000-0000-0000-000000000000';

  ValueListenable<Box<SettingsModel>>? _listenable;

  SettingsNotifier(this._userId, this._ref)
    : super(SettingsModel(userId: _userId)) {
    _loadSettings();
    // Settings pulled from the server by a background sync must show up
    // without restarting the app.
    try {
      _listenable = SettingStorage.getBox().listenable()
        ..addListener(_onBoxChange);
    } catch (e) {
      print('Error listening to settings: $e');
    }
  }

  void _onBoxChange() {
    if (!mounted) return;
    final box = SettingStorage.getBox();
    final setting = box.get(defaultSettingId) ?? box.values.firstOrNull;
    if (setting != null && setting.userId == _userId) {
      state = setting;
    }
  }

  @override
  void dispose() {
    _listenable?.removeListener(_onBoxChange);
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final box = SettingStorage.getBox();
      final setting = box.values.first;
      if (setting.userId != _userId) {
        setting.userId = _userId;
        await box.put(defaultSettingId, setting);
      }
      state = setting;
    } catch (e) {
      print('Error loading settings: $e');
    }
  }

  Future<void> updateUserId(String newUserId) async {
    _userId = newUserId;
    final box = SettingStorage.getBox();
    final setting = box.values.first;
    if (setting.userId != newUserId) {
      setting.userId = newUserId;
      await box.put(defaultSettingId, setting);
      state = setting;
    }
  }

  Future<void> _saveSettings(SettingsModel newState) async {
    try {
      final box = SettingStorage.getBox();
      newState.userId = _userId;
      await box.put(defaultSettingId, newState);
      if (mounted) state = newState;
    } catch (e) {
      print('Error saving settings: $e');
      return;
    }
    // Push the change. Fire-and-forget: the setting is saved locally and
    // stays syncPending until the push succeeds.
    if (newState.syncPending) {
      _ref.read(syncControllerProvider).sync();
    }
  }

  Future<void> updateLanguage(Language languageCode) async {
    await _saveSettings(
      state.copyWith(language: languageCode, syncPending: true),
    );
  }

  Future<void> updateCurrency(Currency currencyCode) async {
    await _saveSettings(
      state.copyWith(currency: currencyCode, syncPending: true),
    );
  }

  Future<void> updateTheme(ThemeMode themeMode) async {
    await _saveSettings(
      state.copyWith(themeMode: themeMode, syncPending: true),
    );
  }

  Future<void> updateNotifications(bool enabled) async {
    await _saveSettings(
      state.copyWith(notificationsEnabled: enabled, syncPending: true),
    );
  }

  Future<void> updateReminderTime(TimeOfDay time) async {
    await _saveSettings(state.copyWith(reminderTime: time, syncPending: true));
  }

  Future<void> updateSyncPreference(bool syncPreference) async {
    await _saveSettings(
      state.copyWith(syncSettings: syncPreference, syncPending: true),
    );
  }

  Future<void> updateUtilizationAlertThreshold(int threshold) async {
    await _saveSettings(
      state.copyWith(utilizationAlertThreshold: threshold, syncPending: true),
    );
  }

  Future<void> updateNotificationScanning(bool enabled) async {
    await _saveSettings(
      state.copyWith(
        notificationScanningEnabled: enabled,
        syncPending: true,
      ),
    );
  }

  Future<void> updateNotificationAutoMarkPaid(bool autoMark) async {
    await _saveSettings(
      state.copyWith(
        notificationAutoMarkPaid: autoMark,
        syncPending: true,
      ),
    );
  }

  void refresh() {
    _loadSettings();
  }
}
