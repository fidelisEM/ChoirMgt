import 'package:flutter/material.dart';

import 'app_brightness.dart';

class AppColors {
  // Primary Colors
  static const Color primary = Color(0xFF6366F1);
  static const Color primaryDark = Color(0xFF4F46E5);
  static const Color primaryLight = Color(0xFF818CF8);

  // Secondary Colors
  static const Color secondary = Color(0xFF06D6A0);
  static const Color secondaryDark = Color(0xFF059669);
  static const Color secondaryLight = Color(0xFF34D399);

  // Accent Colors
  static const Color accent = Color(0xFFFFB800);
  static const Color accentDark = Color(0xFFF59E0B);
  static const Color accentLight = Color(0xFFFBBF24);

  // Status Colors
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Neutral Colors - Light Theme
  static const Color white = Color(0xFFFFFFFF);
  static Color get gray50 =>
      AppBrightness.pick(const Color(0xFFF8FAFC), const Color(0xFF0B1220));
  static Color get gray100 =>
      AppBrightness.pick(const Color(0xFFF1F5F9), const Color(0xFF131D30));
  static Color get gray200 =>
      AppBrightness.pick(const Color(0xFFE2E8F0), const Color(0xFF26324A));
  static Color get gray300 =>
      AppBrightness.pick(const Color(0xFFCBD5E1), const Color(0xFF334155));
  static Color get gray400 =>
      AppBrightness.pick(const Color(0xFF94A3B8), const Color(0xFF8494AB));
  static Color get gray500 =>
      AppBrightness.pick(const Color(0xFF64748B), const Color(0xFF9AA8BC));
  static Color get gray600 =>
      AppBrightness.pick(const Color(0xFF475569), const Color(0xFFB4C0D1));
  static Color get gray700 =>
      AppBrightness.pick(const Color(0xFF334155), const Color(0xFFCBD5E1));
  static Color get gray800 =>
      AppBrightness.pick(const Color(0xFF1E293B), const Color(0xFFE2E8F0));
  static Color get gray900 =>
      AppBrightness.pick(const Color(0xFF0F172A), const Color(0xFFF1F5F9));

  /// The colour of a card or sheet: white, or the dark card colour.
  static Color get surface =>
      AppBrightness.pick(Colors.white, const Color(0xFF131D30));

  /// A hue used for text or an icon, made light enough to read on a dark card
  /// (about 4.5:1) when the app is dark. Unchanged in light mode.
  static Color readable(Color c) {
    if (!AppBrightness.dark) return c;
    final card = surface.computeLuminance();
    double ratio(Color x) {
      final l = x.computeLuminance();
      return (l > card ? l + 0.05 : card + 0.05) /
          (l > card ? card + 0.05 : l + 0.05);
    }

    var out = c;
    for (var t = 0.0; t <= 0.9 && ratio(out) < 4.5; t += 0.1) {
      out = Color.lerp(c, Colors.white, t)!;
    }
    return out;
  }

  // Dark Theme Colors
  static const Color darkBackground = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkCard = Color(0xFF334155);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, primaryLight],
  );

  static const LinearGradient secondaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [secondary, secondaryLight],
  );

  static LinearGradient get backgroundGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [gray50, gray100],
  );

  static const LinearGradient darkBackgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [darkBackground, darkSurface],
  );

  // Glass Effect Colors
  static Color glassLight = white.withValues(alpha: 0.1);
  static Color glassDark = white.withValues(alpha: 0.05);
  static Color glassBorder = white.withValues(alpha: 0.2);

  // Shadow Colors
  static Color shadowLight = Colors.black.withValues(alpha: 0.1);
  static Color shadowMedium = Colors.black.withValues(alpha: 0.15);
  static Color shadowStrong = Colors.black.withValues(alpha: 0.25);
}
