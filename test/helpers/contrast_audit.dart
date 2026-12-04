import 'dart:math' as math;

import 'package:choir_management_system/theme/app_dark_theme.dart';
import 'package:choir_management_system/theme/app_brightness.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The theme a test screen should use: the dark one while a test has switched
/// the app to dark, the default otherwise.
ThemeData? testTheme() => AppBrightness.dark ? buildDarkTheme() : null;

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrastRatio(Color a, Color b) {
  final l1 = _lum(a), l2 = _lum(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Color _over(Color top, Color below) => Color.alphaBlend(top, below);

/// The colour painted behind [el]: the nearest opaque fill above it, with any
/// see-through fills in between laid over it.
Color backgroundBehind(Element el) {
  final layers = <Color>[];
  Color? base;
  el.visitAncestorElements((a) {
    final w = a.widget;
    Color? c;
    if (w is DecoratedBox) {
      final d = w.decoration;
      if (d is BoxDecoration) {
        c =
            d.color ??
            (d.gradient is LinearGradient
                ? (d.gradient as LinearGradient).colors.first
                : null);
      }
    } else if (w is ColoredBox) {
      c = w.color;
    } else if (w is Material) {
      if (w.type != MaterialType.transparency) {
        c = w.color ?? Theme.of(a).canvasColor;
      }
    } else if (w is Scaffold) {
      c = w.backgroundColor ?? Theme.of(a).scaffoldBackgroundColor;
    } else if (w is AppBar) {
      c = w.backgroundColor;
    }
    if (c != null) {
      if (c.a >= 0.95) {
        base = c;
        return false;
      }
      if (c.a > 0) layers.add(c);
    }
    return true;
  });
  var out = base ?? Colors.white;
  for (final l in layers.reversed) {
    out = _over(l, out);
  }
  return out;
}

/// The contrast of every piece of text on screen, keyed by the words, taking
/// the lowest where the same words appear twice. For comparing light with dark.
Map<String, double> contrastByText(WidgetTester tester) {
  final out = <String, double>{};
  for (final el in find.byType(Text).evaluate()) {
    final w = el.widget as Text;
    final text = w.data ?? w.textSpan?.toPlainText() ?? '';
    if (text.trim().isEmpty) continue;
    var inAvatar = false;
    el.visitAncestorElements((a) {
      if (a.widget is CircleAvatar) inAvatar = true;
      return !inAvatar;
    });
    if (inAvatar) continue;
    final fg = DefaultTextStyle.of(el).style.merge(w.style).color;
    if (fg == null || fg.a < 0.7) continue;
    final bg = backgroundBehind(el);
    final ratio = contrastRatio(_over(fg, bg), bg);
    final prev = out[text];
    if (prev == null || ratio < prev) out[text] = ratio;
  }
  return out;
}

/// Text that dark mode made harder to read: below [min] in dark, and worse
/// than it was in light by more than [slack]. Words that are poor in both
/// modes are a light-mode problem, not a dark-mode one.
List<String> madeWorseByDark(
  Map<String, double> light,
  Map<String, double> dark, {
  double min = 3.0,
  double slack = 0.7,
}) => [
  for (final e in dark.entries)
    if (e.value < min && e.value < (light[e.key] ?? 21) - slack)
      '"${e.key.length > 40 ? e.key.substring(0, 40) : e.key}" '
          'dark ${e.value.toStringAsFixed(2)} (light ${(light[e.key] ?? 0).toStringAsFixed(2)})',
];

/// Every piece of text on screen that is hard to read against what is behind
/// it: below [min] contrast (3 is the floor for large text; small text should
/// be 4.5). Returns one readable line for each.
List<String> hardToRead(WidgetTester tester, {double min = 3.0}) {
  final out = <String>[];
  for (final el in find.byType(Text).evaluate()) {
    final w = el.widget as Text;
    final text = w.data ?? w.textSpan?.toPlainText() ?? '';
    if (text.trim().isEmpty) continue;
    // An initial in an avatar is a large decorative letter on a tinted fill.
    var inAvatar = false;
    el.visitAncestorElements((a) {
      if (a.widget is CircleAvatar) inAvatar = true;
      return !inAvatar;
    });
    if (inAvatar) continue;
    final style = DefaultTextStyle.of(el).style.merge(w.style);
    final fg = style.color;
    if (fg == null) continue;
    // Disabled controls and hints are meant to be faint.
    if (fg.a < 0.7) continue;
    final bg = backgroundBehind(el);
    final seen = _over(fg, bg);
    final ratio = contrastRatio(seen, bg);
    if (ratio < min) {
      out.add(
        '"${text.length > 40 ? text.substring(0, 40) : text}" '
        'ratio ${ratio.toStringAsFixed(2)} '
        'text ${fg.toARGB32().toRadixString(16)} on ${bg.toARGB32().toRadixString(16)}',
      );
    }
  }
  return out;
}
