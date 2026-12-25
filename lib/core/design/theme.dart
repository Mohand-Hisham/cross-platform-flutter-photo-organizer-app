import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

TextStyle _face(String family, double size, double weight, double height, [double spacing = 0]) => TextStyle(
  fontFamily: family,
  fontSize: size,
  height: height,
  letterSpacing: spacing,
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  fontVariations: [FontVariation('wght', weight)],
);

TextTheme _type(Palette p) {
  TextStyle d(double s, double h) => _face('Bricolage', s, 700, h, -0.02 * s).copyWith(color: p.ink);
  TextStyle b(double s, double w, double h, [Color? c]) => _face('Figtree', s, w, h).copyWith(color: c ?? p.ink);
  return TextTheme(
    displayLarge: d(44, 1.05), displayMedium: d(36, 1.08), displaySmall: d(30, 1.12),
    headlineLarge: d(28, 1.15), headlineMedium: d(24, 1.2), headlineSmall: d(20, 1.25),
    titleLarge: d(20, 1.25), titleMedium: b(16, 600, 1.35), titleSmall: b(14, 600, 1.35),
    bodyLarge: b(16, 400, 1.5), bodyMedium: b(15, 400, 1.45), bodySmall: b(13, 400, 1.4, p.muted),
    labelLarge: b(15, 600, 1.2), labelMedium: b(13, 600, 1.2), labelSmall: b(12, 500, 1.2, p.muted),
  );
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final p = dark ? Palette.dark : Palette.light;
  final text = _type(p);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2342D0), brightness: brightness).copyWith(
    primary: p.cobalt, onPrimary: p.onCobalt, primaryContainer: p.glaze, onPrimaryContainer: p.onGlaze,
    secondary: p.cobalt, onSecondary: p.onCobalt, secondaryContainer: p.glaze, onSecondaryContainer: p.onGlaze,
    tertiary: p.saffron, surface: p.ground, onSurface: p.ink, onSurfaceVariant: p.muted, outline: p.line,
    outlineVariant: p.line, error: p.danger, surfaceContainerLowest: p.surface, surfaceContainerLow: p.surface,
    surfaceContainer: p.surface, surfaceContainerHigh: p.raised, surfaceContainerHighest: p.raised,
    inverseSurface: p.ink, onInverseSurface: p.ground,
  );
  final control = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
  OutlineInputBorder field(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.control), borderSide: BorderSide(color: c, width: w));

  return ThemeData(
    useMaterial3: true, brightness: brightness, colorScheme: scheme, scaffoldBackgroundColor: p.ground,
    textTheme: text, fontFamily: 'Figtree', extensions: [p], splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: p.ground, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
      centerTitle: false, titleTextStyle: text.titleLarge, foregroundColor: p.ink,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      shape: control, padding: buttonPadding, minimumSize: const Size(64, 50), textStyle: text.labelLarge,
      disabledBackgroundColor: p.raised, disabledForegroundColor: p.muted)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      shape: control, padding: buttonPadding, minimumSize: const Size(64, 50), textStyle: text.labelLarge,
      foregroundColor: p.ink, side: BorderSide(color: p.line))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      shape: control, textStyle: text.labelLarge, foregroundColor: p.cobalt, minimumSize: const Size(48, 48))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: p.surface, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      hintStyle: text.bodyMedium!.copyWith(color: p.muted), labelStyle: text.bodyMedium!.copyWith(color: p.muted),
      border: field(p.line), enabledBorder: field(p.line), focusedBorder: field(p.cobalt, 2),
      errorBorder: field(p.danger), focusedErrorBorder: field(p.danger, 2), errorMaxLines: 3),
    cardTheme: CardThemeData(color: p.surface, elevation: 0, margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card))),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: p.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)))),
    dialogTheme: DialogThemeData(backgroundColor: p.surface, surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge, contentTextStyle: text.bodyMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.sheet))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: p.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: p.ground), actionTextColor: dark ? const Color(0xFF2342D0) : const Color(0xFFB9C6FF),
      shape: control),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface, selectedColor: p.glaze, side: BorderSide(color: p.line), showCheckmark: false,
      labelStyle: text.labelMedium, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    sliderTheme: SliderThemeData(trackHeight: 4, activeTrackColor: p.cobalt, inactiveTrackColor: p.raised,
      thumbColor: p.cobalt, overlayColor: p.cobalt.withValues(alpha: .12)),
    listTileTheme: ListTileThemeData(iconColor: p.muted, titleTextStyle: text.titleMedium, subtitleTextStyle: text.bodySmall,
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 2)),
    popupMenuTheme: PopupMenuThemeData(color: p.surface, surfaceTintColor: Colors.transparent, shape: control, textStyle: text.bodyMedium),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.cobalt, linearTrackColor: p.raised),
  );
}
