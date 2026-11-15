import 'package:card_nudge/constants/app_routes.dart';
import 'package:card_nudge/presentation/screens/dashboard_screen.dart';
import '../screens/spend_analysis_screen.dart';
import '../screens/emi_calculator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/supabase_provider.dart';
import '../providers/sync_provider.dart';
import '../widgets/auth_progress_widget.dart';
import '../screens/auth_screen.dart';
import '../screens/error_screen.dart';
import '../screens/card_details_screen.dart';
import '../providers/credit_card_provider.dart';
import '../screens/loading_screen.dart';
import '../screens/setting_screen.dart';
import '../screens/home_screen.dart';
import '../providers/user_provider.dart';

final notificationNavigatorKey = GlobalKey<NavigatorState>();

/// Controls the currently active tab index in HomeScreen (0: Dashboard, 1: Cards, 2: Dues, 3: Settings).
final homeTabIndexProvider = StateProvider<int>((ref) => 0);

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.root,
    navigatorKey: notificationNavigatorKey,
    redirect: (context, state) {
      final supabaseService = ref.read(supabaseServiceProvider);
      final user = ref.read(userProvider);
      final isAuthenticated =
          supabaseService.isAuthenticated || user?.id == 'demo-user';

      final isAuthRoute =
          state.matchedLocation == AppRoutes.auth ||
          state.matchedLocation == AppRoutes.loginCallback;

      final isErrorRoute = state.matchedLocation == AppRoutes.error;

      // Unauthenticated users can only access auth routes and error
      if (!isAuthenticated && !isAuthRoute && !isErrorRoute) {
        return AppRoutes.auth;
      }

      // Authenticated users hitting /auth should go to root (which handles initialized vs first-time)
      if (isAuthenticated && state.matchedLocation == AppRoutes.auth) {
        return AppRoutes.root;
      }

      // Root route decision: authenticated users with existing local data go straight to /home
      if (isAuthenticated && state.matchedLocation == AppRoutes.root) {
        final syncService = ref.read(syncServiceProvider);

        if (syncService.isInitialized(user?.id)) {
          // Data already exists locally — skip AuthProgress, go to home
          // Trigger background sync (fire-and-forget)
          // Deferred so the status update never happens mid-navigation.
          Future.microtask(() => ref.read(syncControllerProvider).sync());

          return AppRoutes.home;
        }
        // Not initialized — fall through to show AuthProgress for first-time sync
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.root,
        name: AppRoutes.rootName,
        builder: (context, state) {
          final isAuthenticated =
              ref.watch(supabaseServiceProvider).isAuthenticated ||
              ref.watch(userProvider)?.id == 'demo-user';
          // If authenticated but not initialized, show AuthProgress for initial sync
          // If not authenticated, show AuthScreen
          return isAuthenticated ? const AuthProgress() : const AuthScreen();
        },
      ),
      GoRoute(
        path: AppRoutes.home,
        name: AppRoutes.homeName,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        name: AppRoutes.settingsName,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.dashboard,
        name: AppRoutes.dashboardName,
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.spendAnalysis,
        name: AppRoutes.spendAnalysisName,
        builder: (context, state) => const SpendAnalysisScreen(),
      ),
      GoRoute(
        path: AppRoutes.emiCalculator,
        name: AppRoutes.emiCalculatorName,
        builder: (context, state) {
          final cardId = state.uri.queryParameters['cardId'];
          return EmiCalculatorScreen(initialCardId: cardId);
        },
      ),
      GoRoute(
        path: AppRoutes.cardDetails,
        name: AppRoutes.cardDetailsName,
        builder: (context, state) {
          final cardId = state.pathParameters['cardId']!;
          final isAuthenticated =
              ref.watch(supabaseServiceProvider).isAuthenticated ||
              ref.watch(userProvider)?.id == 'demo-user';

          if (!isAuthenticated) {
            return const AuthScreen();
          }

          final cardAsync = ref.watch(creditCardProvider);
          if (cardAsync.isLoading) {
            return const LoadingIndicatorScreen();
          }

          final cards = cardAsync.valueOrNull;
          if (cards == null) {
            return const ErrorScreen(message: 'Cards not found.');
          }

          final card = cards.where((c) => c.id == cardId).firstOrNull;
          if (card == null) {
            return ErrorScreen(message: 'Card with ID $cardId not found.');
          }

          return CardDetailsScreen(card: card);
        },
      ),
      GoRoute(
        path: AppRoutes.auth,
        name: AppRoutes.authName,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.loginCallback,
        name: AppRoutes.loginCallbackName,
        redirect: (context, state) {
          // Supabase automatically handles the OAuth callback on app startup.
          // Manually calling getSessionFromUrl again causes a PKCE code verifier error.
          // Simply redirect to root to continue the flow.
          return AppRoutes.root;
        },
      ),
      GoRoute(
        path: AppRoutes.sync,
        name: AppRoutes.syncName,
        builder: (context, state) => const AuthProgress(),
      ),
      GoRoute(
        path: AppRoutes.error,
        name: AppRoutes.errorName,
        builder: (context, state) {
          final message =
              state.uri.queryParameters['message'] ?? 'An error occurred';
          return ErrorScreen(message: message);
        },
      ),
    ],
    errorBuilder:
        (context, state) => const ErrorScreen(message: 'Route not found'),
  );
});
