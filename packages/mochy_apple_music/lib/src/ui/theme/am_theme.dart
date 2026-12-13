import 'package:flutter/material.dart';

/// Design tokens for the Apple Music module.
///
/// Editorial, artwork-led and quiet: near-black / near-white grounds, no
/// borders, generous spacing, a strong type scale. The accent is Mochy's own
/// brand colour (the host theme's primary), so the module reads as part of
/// Mochy rather than a copy of another app.
@immutable
class AmTheme extends ThemeExtension<AmTheme> {
  const AmTheme({
    required this.brightness,
    required this.accent,
    required this.onAccent,
    required this.background,
    required this.surface,
    required this.elevated,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.separator,
    required this.skeleton,
  });

  final Brightness brightness;
  final Color accent;
  final Color onAccent;
  final Color background;
  final Color surface;
  final Color elevated;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color separator;
  final Color skeleton;

  bool get isDark => brightness == Brightness.dark;

  // Spacing
  static const double gutter = 20;
  static const double gap = 12;
  static const double sectionGap = 32;

  // Radii
  static const double radiusSmall = 6;
  static const double radiusCard = 10;
  static const double radiusLarge = 14;

  // Motion
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 520);
  static const Curve emphasized = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Builds tokens from Mochy's theme. Explicit `AmTheme` extensions on the
  /// host theme win, so Mochy can override any token.
  static AmTheme of(BuildContext context) {
    final theme = Theme.of(context);
    final override = theme.extension<AmTheme>();
    if (override != null) return override;
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    return AmTheme(
      brightness: theme.brightness,
      accent: accent,
      onAccent: theme.colorScheme.onPrimary,
      background: dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
      surface: dark ? const Color(0xFF121214) : const Color(0xFFF4F4F6),
      elevated: dark ? const Color(0xFF1C1C1F) : const Color(0xFFFFFFFF),
      textPrimary: dark ? const Color(0xFFF5F5F7) : const Color(0xFF111113),
      textSecondary: dark ? const Color(0xFF9A9AA1) : const Color(0xFF6E6E76),
      textTertiary: dark ? const Color(0xFF636369) : const Color(0xFFA1A1A8),
      separator: dark ? const Color(0x1FFFFFFF) : const Color(0x14000000),
      skeleton: dark ? const Color(0xFF1A1A1D) : const Color(0xFFECECEF),
    );
  }

  // ───────────── Type scale ─────────────

  TextStyle get largeTitle => TextStyle(fontSize: 34, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: textPrimary);
  TextStyle get title1 => TextStyle(fontSize: 28, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: textPrimary);
  TextStyle get title2 => TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: textPrimary);
  TextStyle get title3 => TextStyle(fontSize: 20, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: textPrimary);
  TextStyle get headline => TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: textPrimary);
  TextStyle get body => TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w400, letterSpacing: -0.1, color: textPrimary);
  TextStyle get callout => TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w500, color: textPrimary);
  TextStyle get subhead => TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w400, color: textSecondary);
  TextStyle get footnote => TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w400, color: textSecondary);
  TextStyle get caption => TextStyle(fontSize: 12, height: 1.25, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: textTertiary);
  TextStyle get eyebrow => TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: textSecondary);

  @override
  AmTheme copyWith({Color? accent}) => AmTheme(
        brightness: brightness,
        accent: accent ?? this.accent,
        onAccent: onAccent,
        background: background,
        surface: surface,
        elevated: elevated,
        textPrimary: textPrimary,
        textSecondary: textSecondary,
        textTertiary: textTertiary,
        separator: separator,
        skeleton: skeleton,
      );

  @override
  AmTheme lerp(covariant AmTheme? other, double t) {
    if (other == null) return this;
    return AmTheme(
      brightness: t < 0.5 ? brightness : other.brightness,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      elevated: Color.lerp(elevated, other.elevated, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      separator: Color.lerp(separator, other.separator, t)!,
      skeleton: Color.lerp(skeleton, other.skeleton, t)!,
    );
  }
}

/// Small colour helpers for artwork-derived backgrounds.
extension AmColor on Color {
  /// Relative luminance in 0–1.
  double get luminance => computeLuminance();

  Color darken(double amount) {
    final hsl = HSLColor.fromColor(this);
    return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
  }

  Color lighten(double amount) {
    final hsl = HSLColor.fromColor(this);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  /// A version of this colour suitable as a full-screen player ground:
  /// rich but dark enough for white text.
  Color asPlayerGround() {
    final hsl = HSLColor.fromColor(this);
    final l = hsl.lightness.clamp(0.12, 0.34);
    final s = (hsl.saturation * 0.9).clamp(0.0, 0.85);
    return hsl.withLightness(l).withSaturation(s).toColor();
  }
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

String formatLongDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h > 0) return '$h hr $m min';
  return '${d.inMinutes} min';
}

/// Human labels for Apple's `audioVariants`.
String? audioVariantLabel(String v) => switch (v) {
      'lossless' => 'Lossless',
      'hi-res-lossless' => 'Hi-Res Lossless',
      'dolby-atmos' => 'Dolby Atmos',
      'dolby-audio' => 'Dolby Audio',
      'lossy-stereo' => 'AAC',
      _ => null,
    };
