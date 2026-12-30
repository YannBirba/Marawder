import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Parchment for planning, dark neutral ink around the photos: a coloured
/// surround distorts how exposure and tones are judged.
abstract final class Hue {
  static const paper = Color(0xFFEFE3C6);
  static const sheet = Color(0xFFF8F0DC);
  static const ink = Color(0xFF2B1D12);
  static const soft = Color(0xFF6B5236);
  static const line = Color(0xFFC9B48A);
  static const oxblood = Color(0xFF7A2318);
  static const moss = Color(0xFF3C5A2A);

  static const night = Color(0xFF151515);
  static const nightRaised = Color(0xFF242424);
  static const nightText = Color(0xFFE8E4DC);
  static const nightSoft = Color(0xFFA5A19A);
  static const keep = Color(0xFF8FBF6A);
  static const reject = Color(0xFFE58A78);
  static const gold = Color(0xFFE3B95B);
}

const headline = 'IM Fell English';

ThemeData parchmentTheme() => _theme(
  const ColorScheme(
    brightness: Brightness.light,
    primary: Hue.ink,
    onPrimary: Hue.sheet,
    secondary: Hue.oxblood,
    onSecondary: Hue.sheet,
    error: Hue.oxblood,
    onError: Hue.sheet,
    surface: Hue.paper,
    onSurface: Hue.ink,
    onSurfaceVariant: Hue.soft,
    outline: Hue.soft,
    outlineVariant: Hue.line,
    surfaceContainerHighest: Hue.sheet,
    surfaceContainerHigh: Hue.sheet,
    surfaceContainer: Hue.sheet,
    surfaceContainerLow: Hue.sheet,
  ),
);

ThemeData nightTheme() => _theme(
  const ColorScheme(
    brightness: Brightness.dark,
    primary: Hue.gold,
    onPrimary: Hue.night,
    secondary: Hue.gold,
    onSecondary: Hue.night,
    error: Hue.reject,
    onError: Hue.night,
    surface: Hue.night,
    onSurface: Hue.nightText,
    onSurfaceVariant: Hue.nightSoft,
    outline: Hue.nightSoft,
    outlineVariant: Color(0xFF3A3A3A),
    surfaceContainerHighest: Hue.nightRaised,
    surfaceContainerHigh: Hue.nightRaised,
    surfaceContainer: Hue.nightRaised,
    surfaceContainerLow: Hue.nightRaised,
  ),
);

ThemeData _theme(ColorScheme colors) {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
  );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'Alegreya Sans',
    scaffoldBackgroundColor: colors.surface,
    splashFactory: InkRipple.splashFactory,
  );
  TextStyle? fell(TextStyle? s) =>
      s?.copyWith(fontFamily: headline, color: colors.onSurface, height: 1.15);
  // Sizes come from the locale later on: they are set here to be scaled.
  final t = Typography.englishLike2021
      .merge(base.textTheme)
      .apply(fontSizeFactor: 1.08);
  return base.copyWith(
    textTheme: t.copyWith(
      displaySmall: fell(t.displaySmall),
      headlineMedium: fell(t.headlineMedium),
      headlineSmall: fell(t.headlineSmall),
      titleLarge: fell(t.titleLarge),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: fell(t.headlineSmall),
      systemOverlayStyle: colors.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 48),
        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 48),
        foregroundColor: colors.onSurface,
        side: BorderSide(color: colors.outline),
        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: shape,
        foregroundColor: colors.secondary,
        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainer,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainer,
      shape: shape,
      titleTextStyle: fell(t.headlineSmall),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Hue.ink,
      contentTextStyle: t.bodyLarge?.copyWith(color: Hue.sheet),
      shape: shape,
      width: 420,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
  );
}
