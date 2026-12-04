import 'dart:math' as math;

import 'package:choir_management_system/controllers/theme_controller.dart';
import 'package:choir_management_system/theme/app_brightness.dart';
import 'package:choir_management_system/theme/app_colors.dart';
import 'package:choir_management_system/widgets/dashboard/dash_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// WCAG contrast ratio of two colours, 1 to 21.
double contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final l1 = lum(a), l2 = lum(b);
  final hi = math.max(l1, l2), lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppBrightness.dark = false;
  });
  tearDown(() => AppBrightness.dark = false);

  ThemeController controller({
    ThemeMode initial = ThemeMode.system,
    Brightness device = Brightness.light,
  }) => ThemeController(
    initial: initial,
    platformBrightness: () => device,
    observePlatform: false,
  );

  group('the choice', () {
    test('follows the device until the person chooses', () {
      expect(controller(device: Brightness.dark).isDarkMode, isTrue);
      expect(controller(device: Brightness.light).isDarkMode, isFalse);
      expect(controller().isSystemMode, isTrue);
    });

    test('light and dark ignore the device', () {
      expect(
        controller(
          initial: ThemeMode.light,
          device: Brightness.dark,
        ).isDarkMode,
        isFalse,
      );
      expect(
        controller(
          initial: ThemeMode.dark,
          device: Brightness.light,
        ).isDarkMode,
        isTrue,
      );
    });

    test(
      'choosing dark switches the colour tokens, light switches them back',
      () async {
        final c = controller();
        await c.setThemeMode(ThemeMode.dark);
        expect(AppBrightness.dark, isTrue);
        await c.setThemeMode(ThemeMode.light);
        expect(AppBrightness.dark, isFalse);
      },
    );

    test('the choice is kept and read back', () async {
      await controller().setThemeMode(ThemeMode.dark);
      final again = controller();
      await again.loadTheme();
      expect(again.themeMode, ThemeMode.dark);
      expect(AppBrightness.dark, isTrue);
    });

    test('with nothing saved it starts on the device setting', () async {
      final c = controller(device: Brightness.dark);
      await c.loadTheme();
      expect(c.themeMode, ThemeMode.system);
      expect(AppBrightness.dark, isTrue);
    });

    test('listeners hear about a change', () async {
      final c = controller();
      var heard = 0;
      c.addListener(() => heard++);
      await c.setThemeMode(ThemeMode.dark);
      expect(heard, greaterThan(0));
    });
  });

  group('the colours', () {
    test('light mode is exactly the old look', () {
      expect(Dash.ink, const Color(0xFF0F1B2D));
      expect(Dash.mute, const Color(0xFF64748B));
      expect(Dash.card, Colors.white);
      expect(Dash.paper, const Color(0xFFF3F5F9));
      expect(AppColors.gray500, const Color(0xFF64748B));
      expect(AppColors.gray800, const Color(0xFF1E293B));
      expect(AppColors.surface, Colors.white);
    });

    test('dark mode changes the surfaces and the text, not the brand', () {
      final lightPaper = Dash.paper;
      final lightNavy = Dash.navy;
      final lightGold = Dash.gold;
      AppBrightness.dark = true;
      expect(Dash.paper, isNot(lightPaper));
      expect(Dash.card, isNot(Colors.white));
      expect(Dash.navy, lightNavy);
      expect(Dash.gold, lightGold);
      expect(AppColors.primary, const Color(0xFF6366F1));
    });

    test('text stays readable on its surface in both modes', () {
      for (final dark in [false, true]) {
        AppBrightness.dark = dark;
        final mode = dark ? 'dark' : 'light';
        for (final surface in [Dash.paper, Dash.card, AppColors.surface]) {
          expect(
            contrast(Dash.ink, surface),
            greaterThan(7),
            reason: 'ink on $surface in $mode',
          );
          expect(
            contrast(Dash.mute, surface),
            // The light page's muted grey was already a little under 4.5.
            greaterThan(dark ? 4.5 : 4.0),
            reason: 'mute on $surface in $mode',
          );
          expect(
            contrast(AppColors.gray800, surface),
            greaterThan(7),
            reason: 'gray800 on $surface in $mode',
          );
          expect(
            contrast(AppColors.gray600, surface),
            greaterThan(4.5),
            reason: 'gray600 on $surface in $mode',
          );
          expect(
            contrast(AppColors.gray500, surface),
            greaterThan(dark ? 4.5 : 4.0),
            reason: 'gray500 on $surface in $mode',
          );
        }
      }
    });

    test('the page and the card can be told apart in dark mode', () {
      AppBrightness.dark = true;
      expect(Dash.paper, isNot(Dash.card));
      expect(contrast(Dash.line, Dash.card), greaterThan(1.1));
    });

    test('gold and navy keep their contrast for header text', () {
      AppBrightness.dark = true;
      expect(contrast(Colors.white, Dash.navy), greaterThan(7));
      expect(contrast(Dash.gold, Dash.navy), greaterThan(4.5));
    });

    test('the page gradient follows the mode', () {
      final light = AppColors.backgroundGradient.colors;
      AppBrightness.dark = true;
      expect(AppColors.backgroundGradient.colors, isNot(light));
    });
  });

  testWidgets('what is on screen changes colour and keeps its state', (
    tester,
  ) async {
    final c = controller();
    await tester.pumpWidget(MaterialApp(home: _Counter(c)));
    await tester.tap(find.byKey(const Key('tap')));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);
    expect(_Counter.lastCard, Colors.white);

    await c.setThemeMode(ThemeMode.dark);
    await tester.pump();
    await tester.pump();
    // Redrawn with the dark card, and the counter was not reset.
    expect(_Counter.lastCard, isNot(Colors.white));
    expect(find.text('count 1'), findsOneWidget);
  });
}

class _Counter extends StatefulWidget {
  const _Counter(this.controller);
  final ThemeController controller;
  static Color? lastCard;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;
  @override
  Widget build(BuildContext context) {
    _Counter.lastCard = Dash.card;
    return Scaffold(
      body: Column(
        children: [
          const _Leaf(),
          GestureDetector(
            key: const Key('tap'),
            onTap: () => setState(() => n++),
            child: Text('count $n'),
          ),
        ],
      ),
    );
  }
}

// A const child: it only redraws because every element is asked to.
class _Leaf extends StatelessWidget {
  const _Leaf();
  @override
  Widget build(BuildContext context) {
    _Counter.lastCard = Dash.card;
    return ColoredBox(color: Dash.card, child: const SizedBox(height: 10));
  }
}
