import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:card_nudge/presentation/providers/setting_provider.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/hive/storage/bank_storage.dart';
import '../data/hive/storage/bill_detection_storage.dart';
import '../data/hive/storage/credit_card_storage.dart';
import '../data/hive/storage/credit_card_summary_storage.dart';
import '../data/hive/storage/delete_queue_entry_storage.dart';
import '../data/hive/storage/payment_storage.dart';
import '../data/hive/storage/setting_storage.dart';
import '../presentation/providers/sync_provider.dart';
import '../presentation/providers/user_provider.dart';
import 'notification_listener_channel.dart';
import 'sync_service.dart';

class SupabaseService {
  final SupabaseClient _client = Supabase.instance.client;
  final Ref _ref;
  final GoogleSignIn _googleSignIn;

  SupabaseService(this._ref)
    : _googleSignIn = GoogleSignIn(
        clientId:
            kIsWeb
                ? dotenv.env['GOOGLE_WEB_CLIENT_ID']
                : dotenv.env['GOOGLE_IOS_CLIENT_ID'],
        serverClientId: kIsWeb ? null : dotenv.env['GOOGLE_WEB_CLIENT_ID'],
        scopes: const ['email', 'profile'],
      );

  // Initialize Supabase and load env variables
  static Future<void> initialize() async {
    await dotenv.load();
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
    );
  }

  // Sign in with GitHub
  Future<void> signInWithGitHub() async {
    try {
      final success = await _client.auth.signInWithOAuth(
        OAuthProvider.github,
        redirectTo:
            kIsWeb
                ? '${Uri.base.origin}/login-callback'
                : 'https://card.fnlsg.in/login-callback',
      );
      if (!success) {
        throw const AuthException('GitHub Sign-In failed');
      }
    } catch (e) {
      rethrow;
    }
  }

  // Sign in with Google
  Future<void> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        final success = await _client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: '${Uri.base.origin}/login-callback',
        );
        if (!success) {
          throw const AuthException('Google Sign-In failed');
        }
        return;
      }

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        throw const AuthException('Google Sign-In cancelled');
      }

      final googleAuth = await googleUser.authentication;
      final accessToken = googleAuth.accessToken;
      final idToken = googleAuth.idToken;

      if (accessToken == null || idToken == null) {
        throw const AuthException('Missing Google authentication tokens');
      }

      final response = await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      if (response.user == null) {
        throw const AuthException('Failed to sign in with Google');
      }
    } catch (e) {
      rethrow;
    }
  }

  // Sign out and clear all local data
  Future<void> signOut() async {
    final isDemo = _ref.read(userProvider)?.id == SyncService.demoUserId;

    Future<void> bestEffort(String step, Future<void> Function() run) async {
      try {
        await run();
      } catch (e) {
        debugPrint('signOut: $step failed: $e');
      }
    }

    if (!isDemo && isAuthenticated) {
      // Push edits that haven't reached the server yet; they would otherwise
      // be wiped with the local data below.
      await bestEffort(
        'final sync',
        () => _ref
            .read(syncServiceProvider)
            .syncData()
            .timeout(const Duration(seconds: 15)),
      );
      await bestEffort('remove device token', removeDeviceToken);
      await bestEffort('google sign-out', () async {
        await _googleSignIn.signOut();
      });
    }

    // A failure in any remote step above must never leave the previous
    // account's (or demo) data on the device for the next login.
    await bestEffort('supabase sign-out', () => _client.auth.signOut());

    // Bill detection data is local-only and holds the user's bank messages.
    // Cleared on its own so a failure here can't block the wipe below.
    await bestEffort('clear bill detection', BillDetectionStorage.clearAll);
    await bestEffort(
      'clear notification buffer',
      NotificationListenerChannel.clearBufferedMessages,
    );

    try {
      await BankStorage.getBox().clear();
      await CreditCardStorage.getBox().clear();
      await CreditCardSummaryStorage.getBox().clear();
      await PaymentStorage.getBox().clear();
      await DeleteQueueEntryStorage.getBox().clear();
      await SettingStorage.getBox().clear();

      // Re-seed default settings so SettingsNotifier doesn't crash on empty box.
      // Store a copy: the box hands out the stored instance, and the settings
      // notifier mutates its userId, which used to corrupt the shared
      // defaultSettings object (it stopped being recognised as default).
      final defaults = SettingStorage.defaultSettings;
      await SettingStorage.getBox().put(
        SettingStorage.defaultUserId,
        defaults.copyWith(
          userId: SettingStorage.defaultUserId,
          updatedAt: defaults.updatedAt,
          syncPending: false,
        ),
      );

      // Clear in-memory user state
      await _ref.read(userProvider.notifier).clearUserDetails();
    } catch (e) {
      throw AuthException('Sign out failed: ${e.toString()}');
    }
  }

  // Auth state changes stream
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  // Check if user is authenticated
  bool get isAuthenticated => _client.auth.currentSession != null;

  // Sync user details with Riverpod
  Future<void> syncUserDetails() async {
    try {
      final user = _client.auth.currentSession?.user;
      if (user == null) {
        throw const AuthException('No authenticated user found');
      }

      final metadata = user.userMetadata ?? {};
      final nameParts = (metadata['name']?.toString() ?? '').split(' ');

      await _ref
          .read(userProvider.notifier)
          .saveUserDetails(
            id: user.id,
            firstName:
                metadata['first_name']?.toString() ??
                (nameParts.isNotEmpty ? nameParts.first : ''),
            lastName:
                metadata['last_name']?.toString() ??
                (nameParts.length > 1 ? nameParts.last : ''),
            email: user.email ?? metadata['email']?.toString() ?? '',
            avatarLink:
                metadata['avatar_url']?.toString() ??
                metadata['picture']?.toString() ??
                '',
          );

      // BUG: It will have the default settings.
      await _ref.read(settingsProvider.notifier).updateUserId(user.id);

      try {
        await initializeNotifications();
      } catch (e) {
        debugPrint('Warning: Failed to initialize notifications: $e');
      }
    } catch (e) {
      throw AuthException('Failed to sync user details: ${e.toString()}');
    }
  }

  Future<bool> isIosSimulator() async {
    if (kIsWeb) return false;
    if (!Platform.isIOS) return false;

    final deviceInfo = DeviceInfoPlugin();
    final iosInfo = await deviceInfo.iosInfo;

    return iosInfo.isPhysicalDevice == false;
  }

  Future<void> initializeNotifications() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // Request permissions
    await messaging.requestPermission();

    // Get the FCM token
    bool isSimulator = await isIosSimulator();
    final token =
        kIsWeb
            ? await messaging.getToken(vapidKey: dotenv.env['FCM_VAPID_KEY'])
            : (isSimulator
                ? await messaging.getAPNSToken()
                : await messaging.getToken());

    final userId = _client.auth.currentUser?.id;
    final platform = kIsWeb ? 'web' : Platform.operatingSystem;

    if (token != null && userId != null) {
      // Check if the token already exists for the user
      // If it does not exist, insert it into the database
      // If it exists, we do not need to insert it again
      final existingToken =
          await _client
              .from('device_tokens')
              .select()
              .eq('user_id', userId)
              .eq('device_token', token)
              .maybeSingle();

      if (existingToken == null) {
        await _client.from('device_tokens').upsert({
          'user_id': userId,
          'device_token': token,
          'platform': platform,
        });
      }
    }

    // Listen for token refresh
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      if (userId != null) {
        final existingToken =
            await _client
                .from('device_tokens')
                .select()
                .eq('user_id', userId)
                .eq('device_token', newToken)
                .maybeSingle();

        if (existingToken == null) {
          await _client.from('device_tokens').upsert({
            'user_id': userId,
            'device_token': newToken,
            'platform': platform,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
        }
      }
    });
  }

  Future<void> removeDeviceToken() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;
    final userId = _client.auth.currentUser?.id;
    final token = await messaging.getToken();
    if (token == null) {
      return; // No token to remove
    }

    if (userId != null) {
      await _client
          .from('device_tokens')
          .delete()
          .eq('user_id', userId)
          .eq('device_token', token);
    }
  }

  SupabaseClient get client => _client;
}
