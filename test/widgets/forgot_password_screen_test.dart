import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/screens/auth/forgot_password_screen.dart';
import 'package:choir_management_system/utils/password_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final requests = <String>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient((request) async {
        requests.add(request.url.path);
        return http.Response(jsonEncode({}), 200, request: request);
      }),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        authFlowType: AuthFlowType.implicit,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(requests.clear);

  test('the checklist follows the password rules', () {
    expect(passwordChecks('', '').values, everyElement(isFalse));
    expect(passwordChecks('abc123', 'abc123').values, everyElement(isTrue));
    expect(passwordChecks('abcdef', 'abc').values.toList(), [
      true,
      true,
      false,
      false,
    ]);
  });

  testWidgets('moves from the email to the code, and back', (tester) async {
    tester.view.physicalSize = const Size(360, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthController()),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: const GetMaterialApp(home: ForgotPasswordScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // A bad address sends nothing.
    await tester.enterText(find.byType(TextFormField), 'nobody');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);

    await tester.enterText(find.byType(TextFormField), 'a@b.com');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(requests.single, endsWith('/recover'));
    expect(find.text('a@b.com'), findsOneWidget);
    expect(find.textContaining('Send code again ('), findsOneWidget);

    // The checklist ticks as the password is typed.
    final fields = find.byType(TextFormField);
    expect(find.byIcon(Icons.check_circle), findsOneWidget); // step 1 done
    await tester.enterText(fields.at(1), 'abc123');
    await tester.enterText(fields.at(2), 'abc123');
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.check_circle), findsNWidgets(5));

    // A mismatch removes that tick once its animation has finished.
    await tester.enterText(fields.at(2), 'abc12');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle), findsNWidgets(4));

    // Another code can be asked for once the countdown ends.
    await tester.pump(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Send code again'), findsOneWidget);

    await tester.tap(find.byTooltip('Change email'));
    await tester.pumpAndSettle();
    expect(find.text('Send code'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
