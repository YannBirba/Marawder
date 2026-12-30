import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ink.dart';

/// Vellum and ink for planning, neutral dark around the photos: a coloured
/// surround distorts how exposure and tones are judged.
abstract final class Hue {
  static const paper = Color(0xFFDDC291);
  static const sheet = Color(0xFFF3E3BD);
  static const ink = Color(0xFF26150A);
  static const soft = Color(0xFF4A2E18);
  static const line = Color(0xFFA17C4C);

  /// Sealing wax.
  static const oxblood = Color(0xFF7E1A13);

  /// Verdigris, the copper green of old maps.
  static const moss = Color(0xFF17493F);

  static const night = Color(0xFF131313);
  static const nightRaised = Color(0xFF232323);
  static const nightText = Color(0xFFEDEAE4);
  static const nightSoft = Color(0xFFA8A6A1);
  static const keep = Color(0xFF63B8A4);
  static const reject = Color(0xFFE07A66);
  static const gold = Color(0xFFDFB256);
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
  const shape = HandCut();
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'Alegreya Sans',
    // The vellum of each route shows through.
    scaffoldBackgroundColor: colors.brightness == Brightness.dark
        ? colors.surface
        : Colors.transparent,
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final p in TargetPlatform.values) p: const SheetOver()},
    ),
  );
  TextStyle? fell(TextStyle? s) =>
      s?.copyWith(fontFamily: headline, color: colors.onSurface, height: 1.15);
  // Sizes come from the locale later on: they are set here to be scaled.
  final t = Typography.englishLike2021
      .merge(base.textTheme)
      .apply(fontSizeFactor: 1.08);
  return base.copyWith(
    textTheme: t.copyWith(
      displayLarge: fell(t.displayLarge),
      displayMedium: fell(t.displayMedium),
      displaySmall: fell(t.displaySmall),
      headlineMedium: fell(t.headlineMedium),
      headlineSmall: fell(t.headlineSmall),
      titleLarge: fell(t.titleLarge),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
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
        minimumSize: const Size(48, 52),
        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w500),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 52),
        foregroundColor: colors.onSurface,
        side: BorderSide(color: colors.outline, width: 1.4),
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
    // No elevation on hand-cut shapes: see [shade].
    dialogTheme: DialogThemeData(
      elevation: 0,
      backgroundColor: colors.surfaceContainer,
      shape: shape,
      titleTextStyle: fell(t.headlineSmall),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: Hue.ink,
      contentTextStyle: t.bodyLarge?.copyWith(color: Hue.sheet),
      shape: shape,
      width: 370,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      elevation: 0,
      backgroundColor: colors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
  );
}
