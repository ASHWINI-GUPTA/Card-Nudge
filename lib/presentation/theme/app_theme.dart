// Card Nudge — Material 3 theme.
//
// Reference implementation of docs/design/DESIGN_LANGUAGE.md.
// Generated from docs/design/tokens.json (seed: app icon blue #005CF4).
//
// Wired in lib/credit_card_app.dart:
//   theme: AppTheme.light(), darkTheme: AppTheme.dark()
import 'package:flutter/material.dart';

/// Brand colours taken from the launcher icon (assets/icons/icon.png).
class BrandColors {
  BrandColors._();
  static const blue = Color(0xFF005CF4);
  static const orange = Color(0xFFF94010); // the bell — the "nudge"
  static const chipGold = Color(0xFFF3B624);
}

/// 4dp spacing scale.
class AppSpace {
  AppSpace._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
  static const double screenMargin = 16;
}

/// Material 3 shape scale (+ the credit-card face).
class AppRadius {
  AppRadius._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 28, cardFace = 20;
  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get sheet =>
      const BorderRadius.vertical(top: Radius.circular(xl));
}

class AppMotion {
  AppMotion._();
  static const standard = Cubic(0.2, 0, 0, 1);
  static const emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1);
  static const emphasizedAccelerate = Cubic(0.3, 0, 0.8, 0.15);
  static const short = Duration(milliseconds: 200);
  static const medium = Duration(milliseconds: 350);
  static const long = Duration(milliseconds: 500);
}

/// Colours that Material 3 has no role for: success and warning.
/// Read with `Theme.of(context).extension<StatusColors>()!` or `context.status`.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
  });

  final Color success, onSuccess, successContainer, onSuccessContainer;
  final Color warning, onWarning, warningContainer, onWarningContainer;

  static const light = StatusColors(
      success: Color(0xFF006D3A),
      onSuccess: Color(0xFFFFFFFF),
      successContainer: Color(0xFF86FAAC),
      onSuccessContainer: Color(0xFF00210E),
      warning: Color(0xFF835400),
      onWarning: Color(0xFFFFFFFF),
      warningContainer: Color(0xFFFFDDB5),
      onWarningContainer: Color(0xFF2A1800),
  );

  static const dark = StatusColors(
      success: Color(0xFF69DD92),
      onSuccess: Color(0xFF00391B),
      successContainer: Color(0xFF00522A),
      onSuccessContainer: Color(0xFF86FAAC),
      warning: Color(0xFFFFB957),
      onWarning: Color(0xFF462B00),
      warningContainer: Color(0xFF643F00),
      onWarningContainer: Color(0xFFFFDDB5),
  );

  @override
  StatusColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
  }) =>
      StatusColors(
        success: success ?? this.success,
        onSuccess: onSuccess ?? this.onSuccess,
        successContainer: successContainer ?? this.successContainer,
        onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
        warning: warning ?? this.warning,
        onWarning: onWarning ?? this.onWarning,
        warningContainer: warningContainer ?? this.warningContainer,
        onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      );

  @override
  StatusColors lerp(ThemeExtension<StatusColors>? other, double t) {
    if (other is! StatusColors) return this;
    return StatusColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  /// Status colours; falls back to the brand set when the ambient theme does
  /// not register the extension (e.g. a bare `ThemeData` in a widget test).
  StatusColors get status {
    final theme = Theme.of(this);
    return theme.extension<StatusColors>() ??
        (theme.brightness == Brightness.dark
            ? StatusColors.dark
            : StatusColors.light);
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(_light, StatusColors.light);
  static ThemeData dark() => _build(_dark, StatusColors.dark);

  static const _light = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF0052DC),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFDBE1FF),
    onPrimaryContainer: Color(0xFF00174B),
    secondary: Color(0xFF595E72),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFDDE1F9),
    onSecondaryContainer: Color(0xFF161B2C),
    tertiary: Color(0xFFA9371B),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFFFDAD2),
    onTertiaryContainer: Color(0xFF3D0700),
    error: Color(0xFFBA1A1A),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410002),
    surface: Color(0xFFFBF8FD),
    onSurface: Color(0xFF1B1B1F),
    surfaceDim: Color(0xFFDBD9DD),
    surfaceBright: Color(0xFFFBF8FD),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF5F3F7),
    surfaceContainer: Color(0xFFEFEDF1),
    surfaceContainerHigh: Color(0xFFE9E7EC),
    surfaceContainerHighest: Color(0xFFE4E2E6),
    onSurfaceVariant: Color(0xFF45464F),
    outline: Color(0xFF757680),
    outlineVariant: Color(0xFFC5C6D0),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF303034),
    onInverseSurface: Color(0xFFF2F0F4),
    inversePrimary: Color(0xFFB4C5FF),
    surfaceTint: Color(0xFF0052DC),
  );

  static const _dark = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFB4C5FF),
    onPrimary: Color(0xFF002A78),
    primaryContainer: Color(0xFF003DA9),
    onPrimaryContainer: Color(0xFFDBE1FF),
    secondary: Color(0xFFC1C5DD),
    onSecondary: Color(0xFF2B3042),
    secondaryContainer: Color(0xFF414659),
    onSecondaryContainer: Color(0xFFDDE1F9),
    tertiary: Color(0xFFFFB4A3),
    onTertiary: Color(0xFF621000),
    tertiaryContainer: Color(0xFF881F05),
    onTertiaryContainer: Color(0xFFFFDAD2),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF131316),
    onSurface: Color(0xFFE4E2E6),
    surfaceDim: Color(0xFF131316),
    surfaceBright: Color(0xFF39393C),
    surfaceContainerLowest: Color(0xFF0D0E11),
    surfaceContainerLow: Color(0xFF1B1B1F),
    surfaceContainer: Color(0xFF1F1F23),
    surfaceContainerHigh: Color(0xFF292A2D),
    surfaceContainerHighest: Color(0xFF343438),
    onSurfaceVariant: Color(0xFFC5C6D0),
    outline: Color(0xFF8F909A),
    outlineVariant: Color(0xFF45464F),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFE4E2E6),
    onInverseSurface: Color(0xFF303034),
    inversePrimary: Color(0xFF0052DC),
    surfaceTint: Color(0xFFB4C5FF),
  );

  static ThemeData _build(ColorScheme c, StatusColors status) {
    final base = ThemeData(useMaterial3: true, colorScheme: c);
    final t = base.textTheme;
    return base.copyWith(
      scaffoldBackgroundColor: c.surface,
      extensions: [status],
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface,
        foregroundColor: c.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: t.titleLarge?.copyWith(color: c.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        backgroundColor: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.secondaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          t.labelMedium?.copyWith(color: c.onSurface),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.primaryContainer,
        foregroundColor: c.onPrimaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
        side: BorderSide(color: c.outline),
        selectedColor: c.secondaryContainer,
        labelStyle: t.labelLarge,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: c.secondaryContainer,
          selectedForegroundColor: c.onSecondaryContainer,
          side: BorderSide(color: c.outline),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: c.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: c.primary, width: 2),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.inverseSurface,
        contentTextStyle: t.bodyMedium?.copyWith(color: c.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xs)),
      ),
      dividerTheme: DividerThemeData(color: c.outlineVariant, space: 1),
      listTileTheme: ListTileThemeData(iconColor: c.onSurfaceVariant),
    );
  }
}
