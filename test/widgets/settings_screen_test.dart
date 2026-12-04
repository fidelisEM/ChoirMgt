import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/screens/settings/settings_screen.dart';
import 'package:choir_management_system/widgets/settings_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  testWidgets('fits a small phone, and one tap changes language', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final language = LanguageController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthController()),
          ChangeNotifierProvider.value(value: language),
        ],
        child: GetMaterialApp(theme: testTheme(), home: const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Kiswahili'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(language.currentLanguageCode, 'sw');
    expect(find.text('Mipangilio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a profile with no name does not break the card', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SettingsProfileCard(name: '', email: 'a@b.com'),
        ),
      ),
    );
    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('dark mode: settings has no hard-to-read text', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthController()),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: GetMaterialApp(theme: testTheme(), home: const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
