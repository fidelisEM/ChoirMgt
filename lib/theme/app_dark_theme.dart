import 'package:flutter/material.dart';

/// The dark look: the same indigo and gold, on deep navy surfaces. The colour
/// tokens in `AppColors` and `Dash` follow the same switch.
ThemeData buildDarkTheme() {
  const surface = Color(0xFF131D30);
  const page = Color(0xFF0B1220);
  const line = Color(0xFF26324A);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF6366F1),
        brightness: Brightness.dark,
      ).copyWith(
        surface: surface,
        surfaceContainerLowest: page,
        surfaceContainerLow: surface,
        surfaceContainer: surface,
        surfaceContainerHigh: const Color(0xFF1A263D),
        surfaceContainerHighest: const Color(0xFF223049),
        primary: const Color(0xFF6366F1),
        onPrimary: Colors.white,
        outline: const Color(0xFF3B4A66),
        outlineVariant: line,
      );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: page,
    canvasColor: page,
    dividerColor: line,
    dividerTheme: const DividerThemeData(color: line),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: Color(0xFFB4C0D1)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: surface,
      shadowColor: Colors.black.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: line),
      ),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: surface),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: surface),
    popupMenuTheme: const PopupMenuThemeData(color: surface),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF0F1828),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF3B4A66)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF3B4A66)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF818CF8), width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF6366F1),
        foregroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Color(0xFF223049),
      contentTextStyle: TextStyle(color: Color(0xFFE6EBF4)),
    ),
  );
}
