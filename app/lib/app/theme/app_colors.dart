import 'package:material_ui/material_ui.dart';

/// NESMA colour palette, taken from the HTML design reference
/// (`--g1`, `--g2`, `--bg`, ... CSS variables), for light and dark mode.
@immutable
class NesmaPalette extends ThemeExtension<NesmaPalette> {
  const NesmaPalette({
    required this.green,
    required this.greenSecondary,
    required this.greenLight,
    required this.greenPale,
    required this.background,
    required this.card,
    required this.text,
    required this.muted,
    required this.border,
    required this.heading,
  });

  /// Main deep agricultural green (`--g1`).
  final Color green;

  /// Buttons and accents (`--g2`).
  final Color greenSecondary;

  /// Chart bars, avatars (`--g3`).
  final Color greenLight;

  /// Soft highlight background (`--g4`).
  final Color greenPale;

  /// Warm cream page background (`--bg`).
  final Color background;

  /// Card surface (`--card`).
  final Color card;

  /// Main text (`--tx`).
  final Color text;

  /// Secondary text (`--mut`).
  final Color muted;

  /// Soft borders (`--bd`).
  final Color border;

  /// Titles (`--hd`).
  final Color heading;

  static const light = NesmaPalette(
    green: Color(0xFF1F4D2E),
    greenSecondary: Color(0xFF2F7A45),
    greenLight: Color(0xFF8CC084),
    greenPale: Color(0xFFE2F1DB),
    background: Color(0xFFF6F0E0),
    card: Color(0xFFFFFFFF),
    text: Color(0xFF1D2A20),
    muted: Color(0xFF5F6F62),
    border: Color(0xFFE4DCC6),
    heading: Color(0xFF1F4D2E),
  );

  static const dark = NesmaPalette(
    green: Color(0xFF1F4D2E),
    greenSecondary: Color(0xFF2F7A45),
    greenLight: Color(0xFF8CC084),
    greenPale: Color(0xFF24402E),
    background: Color(0xFF13201A),
    card: Color(0xFF1B2A21),
    text: Color(0xFFEEF3EA),
    muted: Color(0xFFA3B3A6),
    border: Color(0xFF2C4033),
    heading: Color(0xFFBFE3B4),
  );

  @override
  NesmaPalette copyWith() => this;

  @override
  NesmaPalette lerp(NesmaPalette? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// Fixed status colours used by badges (same in light and dark mode,
/// exactly like `.badge.ok` / `.badge.soon` in the reference).
abstract final class StatusColors {
  static const okBackground = Color(0xFFD6EFCF);
  static const okForeground = Color(0xFF1D5A2A);
  static const soonBackground = Color(0xFFFBE8B5);
  static const soonForeground = Color(0xFF7A5600);
  static const danger = Color(0xFFD9453B);
}

extension NesmaThemeContext on BuildContext {
  NesmaPalette get nesma => Theme.of(this).extension<NesmaPalette>()!;
}
