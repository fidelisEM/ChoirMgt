import 'app_brightness.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens for the redesigned Music Library page and its supporting
/// desktop shell (sidebar + top header).
///
/// Deliberately a separate palette from [AppColors] rather than a change to
/// it -- the rest of the app keeps its existing indigo/gradient look, and
/// only this page adopts the flat blue SaaS look that was requested for it.
class MusicLibraryColors {
  static const Color primary = Color(0xFF1769E0);
  static const Color sidebarDark = Color(0xFF101B2D);
  static Color get background =>
      AppBrightness.pick(Color(0xFFF5F8FC), const Color(0xFF0B1220));
  static Color get card =>
      AppBrightness.pick(Color(0xFFFFFFFF), const Color(0xFF131D30));
  static Color get textPrimary =>
      AppBrightness.pick(Color(0xFF172033), const Color(0xFFE6EBF4));
  static Color get textSecondary =>
      AppBrightness.pick(Color(0xFF6B7280), const Color(0xFF9AA8BC));
  static Color get border =>
      AppBrightness.pick(Color(0xFFE5EAF1), const Color(0xFF26324A));
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static Color get midiAccent =>
      AppBrightness.pick(const Color(0xFF7C3AED), const Color(0xFFB794FF));

  /// A soft blue-tinted wash for the page background -- flat white/gray
  /// read as too plain once seen live, so this keeps the "predominantly
  /// white, light gray and blue" spec while giving the page some depth.
  static LinearGradient get backgroundGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      AppBrightness.pick(const Color(0xFFEAF2FE), const Color(0xFF101A2D)),
      background,
    ],
  );
}

/// Draw the music screens' text with the default font instead of Inter. Only
/// tests set this: they cannot download the font.
bool mlPlainFont = false;

TextStyle mlText({
  double size = 14,
  FontWeight weight = FontWeight.normal,
  Color? color,
  double? height,
}) {
  if (mlPlainFont) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color ?? MusicLibraryColors.textPrimary,
      height: height,
    );
  }
  return GoogleFonts.inter(
    fontSize: size,
    fontWeight: weight,
    color: color ?? MusicLibraryColors.textPrimary,
    height: height,
  );
}
