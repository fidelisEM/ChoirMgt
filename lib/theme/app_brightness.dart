import 'package:flutter/material.dart';

/// Whether the app is drawn dark right now. The colour tokens in `AppColors`
/// and `Dash` read this, so screens that use them change with the theme
/// without being rewritten. It is set once, at the top of the app, from the
/// chosen theme mode and the device setting, and every screen is rebuilt when
/// it changes.
class AppBrightness {
  const AppBrightness._();

  static bool dark = false;

  /// Picks the colour for the current brightness.
  static Color pick(Color light, Color darkColor) => dark ? darkColor : light;

  /// Rebuilds everything on screen, keeping all state, so tokens read the new
  /// brightness. (Const widgets are not rebuilt by a normal theme change.)
  static void rebuildAll() {
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return;
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
  }
}
