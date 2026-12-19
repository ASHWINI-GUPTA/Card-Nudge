import 'package:card_nudge/helper/app_localizations_extension.dart';
import 'package:flutter/material.dart';
import 'package:card_nudge/presentation/theme/app_snack_bar.dart';
import 'package:go_router/go_router.dart';

class NavigationService {
  static Future<T?> navigateTo<T>(BuildContext context, Widget screen) async {
    try {
      return await Navigator.push<T>(
        context,
        MaterialPageRoute(builder: (_) => screen),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('${context.l10n.navigationError}: $e')),
      );
      return null;
    }
  }

  static Future<void> goToRoute(BuildContext context, String routeName) async {
    try {
      final router = GoRouter.of(context);
      const base = {'/', '/home', '/auth', '/sync', '/error', '/login-callback'};
      if (base.contains(routeName)) {
        router.go(routeName);
      } else {
        // Deep links (card details, settings, …) go on top of Home, so Back
        // returns to the app instead of closing it.
        router.go('/home');
        router.push(routeName);
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('${context.l10n.navigationError}: $e')),
      );
    }
  }

  static void pop<T>(BuildContext context, [T? result]) {
    Navigator.pop(context, result);
  }

  static Future<T?> showBottomSheet<T>({
    required BuildContext context,
    required WidgetBuilder builder,
  }) async {
    try {
      return await showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: builder,
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text('${context.l10n.navigationError}: $e')),
      );
      return null;
    }
  }
}
