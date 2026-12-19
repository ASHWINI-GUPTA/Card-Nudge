import 'package:flutter/material.dart';

/// The app's snackbar: auto-dismisses after 10 seconds (also when it has an
/// action) and always has a close button so it can be dismissed earlier.
///
/// Use it exactly like [SnackBar]:
/// `ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(content: Text('…')))`.
class AppSnackBar extends SnackBar {
  const AppSnackBar({
    super.key,
    required super.content,
    super.action,
    super.behavior,
    super.margin,
    super.shape,
    super.backgroundColor,
  }) : super(duration: autoDismiss, persist: false, showCloseIcon: true);

  /// How long a snackbar stays on screen before dismissing itself.
  static const Duration autoDismiss = Duration(seconds: 10);
}
