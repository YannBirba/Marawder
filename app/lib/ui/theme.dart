import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ink.dart';
import 'paper.dart';

/// Vellum and ink for planning, neutral dark around the photos: a coloured
/// surround distorts how exposure and tones are judged.
abstract final class Hue {
  static const paper = Color(0xFFDDC291);
  static const sheet = Color(0xFFF3E3BD);

  /// Instead of vellum, without ornaments.
  static const blank = Color(0xFFFFFDF6);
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

/// What titles are written with now.
String get titleFont => plain ? 'Alegreya Sans' : headline;

ThemeData parchmentTheme() => plain
    ? _theme(
        const ColorScheme(
          brightness: Brightness.light,
          primary: Colors.black,
          onPrimary: Colors.white,
          secondary: Color(0xFF6B0F0A),
          onSecondary: Colors.white,
          error: Color(0xFF6B0F0A),
          onError: Colors.white,
          surface: Hue.blank,
          onSurface: Colors.black,
          onSurfaceVariant: Color(0xFF2B1A0C),
          outline: Colors.black,
          outlineVariant: Colors.black,
          surfaceContainerHighest: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerLow: Colors.white,
        ),
      )
    : _theme(_parchment);

const _parchment = ColorScheme(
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
  const shape = Torn();
  final dark = colors.brightness == Brightness.dark;
  final card = dark ? Stock.card : Stock.paper;
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: plain ? 'Alegreya Sans' : 'Alegreya',
    // The vellum of each route shows through.
    scaffoldBackgroundColor: colors.brightness == Brightness.dark
        ? colors.surface
        : Colors.transparent,
    // What is pressed answers itself: see [Press] and [Scrap].
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: colors.onSurface.withValues(alpha: 0.07),
    hoverColor: colors.onSurface.withValues(alpha: 0.05),
    focusColor: colors.onSurface.withValues(alpha: 0.12),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final p in TargetPlatform.values) p: const SheetOver()},
    ),
  );
  TextStyle? fell(TextStyle? s) => s?.copyWith(
    fontFamily: plain ? 'Alegreya Sans' : headline,
    fontWeight: plain ? FontWeight.w700 : null,
    color: colors.onSurface,
    height: 1.15,
  );
  // Sizes come from the locale later on: they are set here to be scaled.
  final t = Typography.englishLike2021
      .merge(base.textTheme)
      .apply(fontSizeFactor: plain ? 1.2 : 1.1);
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
      style: _scrap(
        dark ? Stock.paper : Stock.ink,
        t,
        dark ? Hue.ink : Hue.sheet,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: _scrap(card, t, colors.onSurface),
    ),
    textButtonTheme: TextButtonThemeData(
      style: _scrap(card, t, dark ? colors.onSurface : colors.secondary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainer.withValues(alpha: 0.6),
      border: InkLine(
        borderSide: BorderSide(color: colors.outline, width: 1.5),
      ),
      enabledBorder: InkLine(
        borderSide: BorderSide(color: colors.outline, width: 1.5),
      ),
      focusedBorder: InkLine(
        borderSide: BorderSide(color: colors.secondary, width: 2.6),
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
      backgroundColor: plain ? Colors.black : const Color(0xFF2E1A0D),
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
    sliderTheme: const SliderThemeData(
      thumbShape: Bead(),
      trackShape: Ruler(),
      overlayShape: RoundSliderOverlayShape(overlayRadius: 0),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.secondary,
      selectionColor: colors.secondary.withValues(alpha: 0.25),
      selectionHandleColor: colors.secondary,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: const ShapeDecoration(color: Hue.ink, shape: HandCut()),
      textStyle: t.bodyMedium?.copyWith(color: Hue.sheet),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.secondary),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
  );
}

ButtonStyle _scrap(Stock stock, TextTheme t, Color ink) => ButtonStyle(
  backgroundBuilder: scrapOf(stock),
  backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  shadowColor: const WidgetStatePropertyAll(Colors.transparent),
  side: const WidgetStatePropertyAll(BorderSide.none),
  elevation: const WidgetStatePropertyAll(0),
  shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
  foregroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.disabled)
        ? ink.withValues(alpha: 0.55)
        : ink,
  ),
  minimumSize: const WidgetStatePropertyAll(Size(52, 46)),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 18, vertical: 10),
  ),
  textStyle: WidgetStatePropertyAll(
    t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
  ),
);

/// Bold and without ornaments, for those who see less well: a setting, or the
/// one of the system.
bool plain = false;
