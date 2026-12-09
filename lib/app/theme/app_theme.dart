import 'package:material_ui/material_ui.dart';

import 'surf_tokens.dart';

/// Font families, bundled under `assets/fonts/` (SIL OFL) so the app works
/// offline.
abstract final class SurfFonts {
  static const String sans = 'Inter';
  static const String mono = 'JetBrainsMono';

  /// Numbers, units and coordinates (v0 `font-mono tabular-nums`).
  static TextStyle monoStyle({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
  }) => TextStyle(
    fontFamily: mono,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

abstract final class AppTheme {
  static ThemeData dark() => _build(SurfTokens.dark, Brightness.dark);
  static ThemeData light() => _build(SurfTokens.light, Brightness.light);

  static ThemeData _build(SurfTokens t, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: t.primary,
      onPrimary: t.onPrimary,
      secondary: SurfTokens.water,
      onSecondary: SurfTokens.paper,
      tertiary: SurfTokens.verified,
      onTertiary: SurfTokens.paper,
      error: SurfTokens.signal,
      onError: SurfTokens.paper,
      surface: t.surface,
      onSurface: t.foreground,
      onSurfaceVariant: t.mutedForeground,
      surfaceContainerLowest: t.background,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.surface,
      surfaceContainerHigh: t.surfaceRaised,
      surfaceContainerHighest: t.surfaceRaised,
      outline: t.hairline,
      outlineVariant: t.hairline,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: SurfFonts.sans,
      scaffoldBackgroundColor: t.background,
      canvasColor: t.background,
      dividerColor: t.hairline,
      extensions: [t],
    );

    final text = base.textTheme.apply(
      bodyColor: t.foreground,
      displayColor: t.foreground,
      fontFamily: SurfFonts.sans,
    );

    RoundedRectangleBorder rounded(double r) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

    return base.copyWith(
      textTheme: text.copyWith(
        // v0: text-5xl font-semibold for headline numbers / titles
        displaySmall: text.displaySmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.5,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
        bodySmall: text.bodySmall?.copyWith(color: t.mutedForeground),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: t.background,
        foregroundColor: t.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SurfTokens.radiusCard),
          side: BorderSide(color: t.hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: t.primary,
          foregroundColor: t.onPrimary,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: SurfFonts.sans,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
          shape: rounded(SurfTokens.radiusLg),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: t.foreground,
          minimumSize: const Size(48, 48),
          side: BorderSide(color: t.hairline),
          shape: rounded(SurfTokens.radiusLg),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.foreground,
          shape: rounded(SurfTokens.radiusLg),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surfaceRaised,
        side: BorderSide(color: t.hairline),
        labelStyle: TextStyle(color: t.foreground, fontSize: 12),
        shape: rounded(SurfTokens.radiusChip),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: SurfTokens.water,
        inactiveTrackColor: t.hairline,
        thumbColor: SurfTokens.water,
        overlayColor: SurfTokens.water.withValues(alpha: 0.15),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? SurfTokens.paper
              : t.mutedForeground,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? SurfTokens.water
              : t.surfaceRaised,
        ),
        trackOutlineColor: WidgetStatePropertyAll(t.hairline),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SurfTokens.radiusLg),
          borderSide: BorderSide(color: t.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SurfTokens.radiusLg),
          borderSide: BorderSide(color: t.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SurfTokens.radiusLg),
          borderSide: const BorderSide(color: SurfTokens.water, width: 2),
        ),
      ),
      dividerTheme: DividerThemeData(color: t.hairline, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.surfaceRaised,
        contentTextStyle: TextStyle(color: t.foreground),
        behavior: SnackBarBehavior.floating,
        shape: rounded(SurfTokens.radiusLg),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(SurfTokens.radiusCard),
          ),
        ),
      ),
    );
  }
}
