import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_brightness.dart';

/// The chosen look: follow the device, light or dark. The choice is kept on
/// the device and applied to the colour tokens (`AppBrightness`), which every
/// screen reads, so the whole app changes at once.
class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeController({
    ThemeMode initial = ThemeMode.system,
    Brightness Function()? platformBrightness,
    bool observePlatform = true,
  }) : _themeMode = initial,
       _platformBrightness =
           platformBrightness ??
           (() =>
               WidgetsBinding.instance.platformDispatcher.platformBrightness),
       _observing = observePlatform {
    if (_observing) WidgetsBinding.instance.addObserver(this);
    _apply();
  }

  static const String _themeKey = 'theme_mode';

  ThemeMode _themeMode;
  final Brightness Function() _platformBrightness;
  final bool _observing;

  ThemeMode get themeMode => _themeMode;

  bool get isDarkMode => switch (_themeMode) {
    ThemeMode.system => _platformBrightness() == Brightness.dark,
    ThemeMode.dark => true,
    ThemeMode.light => false,
  };

  bool get isLightMode => !isDarkMode;
  bool get isSystemMode => _themeMode == ThemeMode.system;

  /// Makes the colour tokens match, and redraws what is on screen.
  void _apply() {
    final wasDark = AppBrightness.dark;
    AppBrightness.dark = isDarkMode;
    if (wasDark != AppBrightness.dark) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => AppBrightness.rebuildAll())
        ..scheduleFrame();
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      _apply();
      notifyListeners();
    }
  }

  /// Reads the saved choice; the device's setting when there is none.
  Future<void> loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _themeMode = switch (prefs.getInt(_themeKey)) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
    _apply();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    _apply();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_themeKey, switch (mode) {
        ThemeMode.system => 0,
        ThemeMode.light => 1,
        ThemeMode.dark => 2,
      });
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  @override
  void dispose() {
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
