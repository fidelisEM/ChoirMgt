import 'package:flutter/material.dart';

/// The dashboard's colours: deep navy, white and a little gold.
class Dash {
  const Dash._();

  static const navy = Color(0xFF0B1F3A);
  static const navyMid = Color(0xFF15345E);
  static const navyLight = Color(0xFF2F5A94);
  static const gold = Color(0xFFC9A24B);
  static const goldSoft = Color(0xFFF6EDD3);
  static const paper = Color(0xFFF3F5F9);
  static const card = Colors.white;
  static const ink = Color(0xFF0F1B2D);
  static const mute = Color(0xFF64748B);
  static const line = Color(0xFFE3E8F0);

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
      color: navy.withValues(alpha: 0.07),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];
}
