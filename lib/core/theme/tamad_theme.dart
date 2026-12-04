import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Semantic design tokens implementing TAMAD's zero-cost visual identity.
@immutable
class TamadPalette extends ThemeExtension<TamadPalette> {
  const TamadPalette({
    required this.background,
    required this.secondaryBackground,
    required this.surface,
    required this.elevatedSurface,
    required this.accent,
    required this.secondaryAccent,
    required this.warmAccent,
    required this.primaryText,
    required this.secondaryText,
    required this.mutedText,
    required this.border,
    required this.error,
    required this.warning,
  });

  final Color background;
  final Color secondaryBackground;
  final Color surface;
  final Color elevatedSurface;
  final Color accent;
  final Color secondaryAccent;
  final Color warmAccent;
  final Color primaryText;
  final Color secondaryText;
  final Color mutedText;
  final Color border;
  final Color error;
  final Color warning;

  static const dark = TamadPalette(
    background: Color(0xFF101118),
    secondaryBackground: Color(0xFF13141C),
    surface: Color(0xFF191923),
    elevatedSurface: Color(0xFF242530),
    accent: Color(0xFFC2ADFF),
    secondaryAccent: Color(0xFFA7E6D4),
    warmAccent: Color(0xFFF0BD94),
    primaryText: Color(0xFFF7F6FC),
    secondaryText: Color(0xFFA09DB2),
    mutedText: Color(0xFF77758B),
    border: Color(0xFF2D2E3D),
    error: Color(0xFFF87171),
    warning: Color(0xFFF5C77A),
  );

  static const light = TamadPalette(
    background: Color(0xFFF8F9FC),
    secondaryBackground: Color(0xFFF0F1F6),
    surface: Color(0xFFFFFFFF),
    elevatedSurface: Color(0xFFF0F1F6),
    accent: Color(0xFF7254C7),
    secondaryAccent: Color(0xFF0E8A72),
    warmAccent: Color(0xFFC26D2D),
    primaryText: Color(0xFF191923),
    secondaryText: Color(0xFF626274),
    mutedText: Color(0xFF838396),
    border: Color(0xFFE3E4EB),
    error: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
  );

  @override
  TamadPalette copyWith({
    Color? background,
    Color? secondaryBackground,
    Color? surface,
    Color? elevatedSurface,
    Color? accent,
    Color? secondaryAccent,
    Color? warmAccent,
    Color? primaryText,
    Color? secondaryText,
    Color? mutedText,
    Color? border,
    Color? error,
    Color? warning,
  }) {
    return TamadPalette(
      background: background ?? this.background,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      surface: surface ?? this.surface,
      elevatedSurface: elevatedSurface ?? this.elevatedSurface,
      accent: accent ?? this.accent,
      secondaryAccent: secondaryAccent ?? this.secondaryAccent,
      warmAccent: warmAccent ?? this.warmAccent,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      mutedText: mutedText ?? this.mutedText,
      border: border ?? this.border,
      error: error ?? this.error,
      warning: warning ?? this.warning,
    );
  }

  @override
  TamadPalette lerp(ThemeExtension<TamadPalette>? other, double t) {
    if (other is! TamadPalette) return this;
    return TamadPalette(
      background: Color.lerp(background, other.background, t)!,
      secondaryBackground: Color.lerp(
        secondaryBackground,
        other.secondaryBackground,
        t,
      )!,
      surface: Color.lerp(surface, other.surface, t)!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      secondaryAccent: Color.lerp(secondaryAccent, other.secondaryAccent, t)!,
      warmAccent: Color.lerp(warmAccent, other.warmAccent, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      border: Color.lerp(border, other.border, t)!,
      error: Color.lerp(error, other.error, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

/// Centralized motion timings matching TAMAD's responsive motion design system.
class TamadMotion {
  static const Duration press = Duration(milliseconds: 100);
  static const Duration smallState = Duration(milliseconds: 190);
  static const Duration itemEntrance = Duration(milliseconds: 260);
  static const Duration pageTransition = Duration(milliseconds: 320);
  static const Duration emphasis = Duration(milliseconds: 420);

  static const Curve standard = Cubic(0.2, 0.8, 0.2, 1.0);
  static const Curve entrance = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve exit = Cubic(0.4, 0.0, 1.0, 1.0);
  static const Curve emphasized = Cubic(0.22, 1.0, 0.36, 1.0);
}

/// A lightly damped spring used for route movement without adding a motion SDK.
///
/// Opacity is animated separately with a bounded curve, so the small spring
/// overshoot is limited to position and scale. Reduced-motion users bypass the
/// transition entirely in [TamadPageTransitionsBuilder].
class TamadSpringCurve extends Curve {
  const TamadSpringCurve();

  @override
  double transformInternal(double t) {
    if (t == 0 || t == 1) return t;
    return 1 - math.exp(-7.2 * t) * math.cos(10.5 * t);
  }
}

/// Native-feeling fade, lift, and spring transition shared by every route.
class TamadPageTransitionsBuilder extends PageTransitionsBuilder {
  const TamadPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.isFirst ||
        MediaQuery.maybeOf(context)?.disableAnimations == true) {
      return child;
    }

    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.72, curve: TamadMotion.entrance),
      reverseCurve: TamadMotion.exit,
    );
    final spring = CurvedAnimation(
      parent: animation,
      curve: const TamadSpringCurve(),
      reverseCurve: TamadMotion.standard,
    );

    return FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.035, 0.025),
          end: Offset.zero,
        ).animate(spring),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1).animate(spring),
          child: child,
        ),
      ),
    );
  }
}

extension TamadPaletteContext on BuildContext {
  TamadPalette get tamad =>
      Theme.of(this).extension<TamadPalette>() ?? TamadPalette.light;
}

ThemeData buildTamadTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final palette = isDark ? TamadPalette.dark : TamadPalette.light;
  final colorScheme = ColorScheme.fromSeed(
    seedColor: palette.accent,
    brightness: brightness,
    surface: palette.surface,
    primary: palette.accent,
    onPrimary: isDark ? const Color(0xFF141122) : Colors.white,
    secondary: palette.secondaryAccent,
    error: palette.error,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: palette.background,
    extensions: [palette],
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Omit iOS/macOS so Flutter keeps the native interactive Cupertino
        // edge-swipe back transition on iPhone and iPad.
        TargetPlatform.android: TamadPageTransitionsBuilder(),
        TargetPlatform.windows: TamadPageTransitionsBuilder(),
        TargetPlatform.linux: TamadPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      foregroundColor: palette.primaryText,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: palette.primaryText,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.border, width: 1),
      ),
    ),
    dividerTheme: DividerThemeData(color: palette.border, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.elevatedSurface,
      hintStyle: TextStyle(color: palette.mutedText),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.accent, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.elevatedSurface,
      selectedColor: palette.accent.withValues(alpha: isDark ? 0.24 : 0.14),
      side: BorderSide(color: palette.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: TextStyle(
        color: palette.primaryText,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
    ),
    bottomAppBarTheme: BottomAppBarThemeData(
      color: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? palette.elevatedSurface : palette.primaryText,
      contentTextStyle: TextStyle(
        color: isDark ? palette.primaryText : Colors.white,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
