import 'package:flutter/material.dart';

import '../../theme/app_brightness.dart';

/// The dashboard's colours: deep navy, white and a little gold.
class Dash {
  const Dash._();

  static const navy = Color(0xFF0B1F3A);
  static const navyMid = Color(0xFF15345E);
  static const navyLight = Color(0xFF2F5A94);
  static const gold = Color(0xFFC9A24B);
  // The colours that change with light and dark: page, card, text, muted
  // text, borders and the soft gold fill. The navy header and the gold stay.
  static Color get goldSoft =>
      AppBrightness.pick(const Color(0xFFF6EDD3), const Color(0xFF3A3220));
  static Color get paper =>
      AppBrightness.pick(const Color(0xFFF3F5F9), const Color(0xFF0B1220));

  /// Dark gold and amber for text on a soft gold chip; lighter on dark.
  static Color get goldInk =>
      AppBrightness.pick(const Color(0xFF7A5C14), const Color(0xFFE7CB7C));
  static Color get amberInk =>
      AppBrightness.pick(const Color(0xFFB45309), const Color(0xFFFBBF77));
  static Color get card =>
      AppBrightness.pick(Colors.white, const Color(0xFF131D30));

  /// Titles and icons in navy; light on dark, where navy would vanish.
  static Color get heading =>
      AppBrightness.pick(const Color(0xFF0B1F3A), const Color(0xFFE6EBF4));

  /// The mid blue used for links and small accents; a lighter blue on dark.
  /// The deeper navy for chart bars and chips; a mid blue on dark.
  static Color get accentDeep =>
      AppBrightness.pick(const Color(0xFF15345E), const Color(0xFF6E93D6));
  static Color get accent =>
      AppBrightness.pick(const Color(0xFF2F5A94), const Color(0xFF8FB4F0));
  static Color get ink =>
      AppBrightness.pick(const Color(0xFF0F1B2D), const Color(0xFFE6EBF4));
  static Color get mute =>
      AppBrightness.pick(const Color(0xFF64748B), const Color(0xFF9AA8BC));
  static Color get line =>
      AppBrightness.pick(const Color(0xFFE3E8F0), const Color(0xFF26324A));

  static const present = Color(0xFF1F9D6B);
  static const late = Color(0xFFE0A100);
  static const absent = Color(0xFFD64545);
  static const excused = Color(0xFF3B6FD4);

  static const headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, navyMid],
  );

  static List<BoxShadow> get shadow => [
    BoxShadow(
      color: (AppBrightness.dark ? Colors.black : navy).withValues(
        alpha: AppBrightness.dark ? 0.35 : 0.07,
      ),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];
}
