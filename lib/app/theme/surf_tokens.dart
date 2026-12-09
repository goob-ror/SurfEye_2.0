import 'package:material_ui/material_ui.dart';

/// SurfEye design tokens, ported 1:1 from the v0 base design
/// (`surfeye-2-0-base-design/app/globals.css`). Colours come from the logo:
/// charcoal, navy, water blue, signal orange and verified green.
///
/// Read them anywhere with `context.surf` (see [SurfTokensX]).
@immutable
class SurfTokens extends ThemeExtension<SurfTokens> {
  const SurfTokens({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.hairline,
    required this.foreground,
    required this.mutedForeground,
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    required this.chart4,
    required this.accentText,
    required this.successText,
    required this.warningText,
  });

  // ── Brand colours: identical in both themes ──────────────────────────────
  static const Color navy = Color(0xFF193759);
  static const Color water = Color(0xFF2D83BC);
  static const Color signal = Color(0xFFED6710);
  static const Color verified = Color(0xFF1E992E);
  static const Color slate = Color(0xFF425366);
  static const Color charcoal = Color(0xFF161717);
  static const Color paper = Color(0xFFFDFEFE);
  static const Color mist = Color(0xFFD7DCDD);

  // ── Radii (Tailwind config: sm 8, md 10, lg 12, chip 12, card 16) ────────
  static const double radiusSm = 8;
  static const double radiusMd = 10;
  static const double radiusLg = 12;
  static const double radiusChip = 12;
  static const double radiusCard = 16;

  // ── Theme-dependent tokens ───────────────────────────────────────────────
  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color hairline;
  final Color foreground;
  final Color mutedForeground;
  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Color onSecondary;
  final Color chart4;

  /// Brand blue / green / orange tuned for text on this theme's surfaces
  /// (≥ 4.5:1). Use the plain brand colours for fills, icons and strokes.
  final Color accentText;
  final Color successText;
  final Color warningText;

  Color get accent => water;
  Color get ring => water;
  Color get destructive => signal;
  List<Color> get chart => [water, signal, verified, chart4, mist];

  /// Dark theme (v0 `:root`). The app follows the device setting.
  static const dark = SurfTokens(
    background: charcoal,
    surface: Color(0xFF1E2122),
    surfaceRaised: Color(0xFF262A2C),
    hairline: Color(0xFF2F3436),
    foreground: paper,
    mutedForeground: Color(0xFF8DA0A2),
    primary: signal,
    onPrimary: charcoal,
    secondary: Color(0xFF262A2C),
    onSecondary: paper,
    chart4: Color(0xFF8DA0A2),
    accentText: Color(0xFF5AAAE0),
    successText: Color(0xFF4CC75E),
    warningText: Color(0xFFF28A45),
  );

  /// v0 `.light`.
  static const light = SurfTokens(
    background: Color(0xFFF6F8F9),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: paper,
    hairline: mist,
    foreground: navy,
    mutedForeground: slate,
    // Orange is the action colour in both themes, as in the logo.
    primary: signal,
    onPrimary: charcoal,
    secondary: Color(0xFFE8ECED),
    onSecondary: navy,
    chart4: slate,
    accentText: Color(0xFF1F6A9C),
    successText: Color(0xFF167A26),
    warningText: Color(0xFFB04A06),
  );

  @override
  SurfTokens copyWith({
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? hairline,
    Color? foreground,
    Color? mutedForeground,
    Color? primary,
    Color? onPrimary,
    Color? secondary,
    Color? onSecondary,
    Color? chart4,
    Color? accentText,
    Color? successText,
    Color? warningText,
  }) {
    return SurfTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      hairline: hairline ?? this.hairline,
      foreground: foreground ?? this.foreground,
      mutedForeground: mutedForeground ?? this.mutedForeground,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      chart4: chart4 ?? this.chart4,
      accentText: accentText ?? this.accentText,
      successText: successText ?? this.successText,
      warningText: warningText ?? this.warningText,
    );
  }

  @override
  SurfTokens lerp(SurfTokens? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SurfTokens(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      hairline: l(hairline, other.hairline),
      foreground: l(foreground, other.foreground),
      mutedForeground: l(mutedForeground, other.mutedForeground),
      primary: l(primary, other.primary),
      onPrimary: l(onPrimary, other.onPrimary),
      secondary: l(secondary, other.secondary),
      onSecondary: l(onSecondary, other.onSecondary),
      chart4: l(chart4, other.chart4),
      accentText: l(accentText, other.accentText),
      successText: l(successText, other.successText),
      warningText: l(warningText, other.warningText),
    );
  }
}

extension SurfTokensX on BuildContext {
  SurfTokens get surf => Theme.of(this).extension<SurfTokens>()!;
}
