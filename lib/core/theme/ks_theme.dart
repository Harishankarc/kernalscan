import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'ks_colors.dart';

/// 8-point spacing rhythm.
abstract final class KsSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;

  /// Minimum touch target (Apple HIG: 44 × 44 pt).
  static const double touch = 44;
}

const tabularFigures = <FontFeature>[FontFeature.tabularFigures()];

/// Semantic colours resolved for the current brightness.
@immutable
class KsPalette extends ThemeExtension<KsPalette> {
  const KsPalette({
    required this.background,
    required this.surface,
    required this.text,
    required this.mutedText,
    required this.accentText,
    required this.accentFill,
    required this.onAccent,
    required this.separator,
    required this.danger,
  });

  final Color background;
  final Color surface;
  final Color text;
  final Color mutedText;

  /// Accent used for text and line icons on [surface]/[background].
  final Color accentText;

  /// Accent used as a button fill. Always mint.
  final Color accentFill;

  /// Text on [accentFill]. Always dark ink.
  final Color onAccent;
  final Color separator;
  final Color danger;

  static const light = KsPalette(
    background: KsColors.frost,
    surface: KsColors.white,
    text: KsColors.ink,
    mutedText: KsColors.mutedOnLight,
    accentText: KsColors.tealOnLight,
    accentFill: KsColors.mint,
    onAccent: KsColors.ink,
    separator: Color(0xFFD9DEE3),
    danger: KsColors.dangerOnLight,
  );

  static const dark = KsPalette(
    background: KsColors.ink,
    surface: KsColors.graphite,
    text: KsColors.frost,
    mutedText: KsColors.mutedOnDark,
    accentText: KsColors.mint,
    accentFill: KsColors.mint,
    onAccent: KsColors.ink,
    separator: KsColors.graphiteLine,
    danger: KsColors.dangerOnDark,
  );

  static KsPalette of(BuildContext context) =>
      Theme.of(context).extension<KsPalette>() ?? light;

  @override
  KsPalette copyWith() => this;

  @override
  KsPalette lerp(ThemeExtension<KsPalette>? other, double t) =>
      t < 0.5 ? this : (other as KsPalette? ?? this);
}

abstract final class KsTheme {
  static ThemeData light() => _build(Brightness.light, KsPalette.light);
  static ThemeData dark() => _build(Brightness.dark, KsPalette.dark);

  static ThemeData _build(Brightness brightness, KsPalette p) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.accentText,
      onPrimary: brightness == Brightness.dark ? KsColors.ink : KsColors.white,
      secondary: p.accentFill,
      onSecondary: p.onAccent,
      error: p.danger,
      onError: KsColors.white,
      surface: p.surface,
      onSurface: p.text,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // Force iOS idioms (scroll physics, page transitions, text selection).
      platform: TargetPlatform.iOS,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.background,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      dividerColor: p.separator,
      extensions: [p],
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: p.accentText,
        scaffoldBackgroundColor: p.background,
        barBackgroundColor: p.surface.withValues(alpha: 0.92),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accentText,
        selectionColor: p.accentFill.withValues(alpha: 0.35),
        selectionHandleColor: p.accentText,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: brightness == Brightness.dark
            ? KsColors.frost
            : KsColors.graphite,
        contentTextStyle: TextStyle(
          color: brightness == Brightness.dark ? KsColors.ink : KsColors.frost,
          fontSize: 15,
        ),
        actionTextColor: brightness == Brightness.dark
            ? KsColors.tealOnLight
            : KsColors.mint,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
