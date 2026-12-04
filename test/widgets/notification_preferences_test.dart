import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/screens/settings/notification_preferences_section.dart';
import 'package:choir_management_system/services/notification_preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final requests = <http.Request>[];
  var saved = <Map<String, dynamic>>[];
  var failReads = false;
  var failWrites = false;

  Future<http.Response> server(http.Request r) async {
    requests.add(r);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (!r.url.path.endsWith('/notification_preferences')) return reply([]);
    if (r.method == 'GET') {
      return failReads ? reply({'message': 'down'}, 500) : reply(saved);
    }
    return failWrites ? reply({'message': 'no'}, 403) : reply([], 201);
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(() {
    requests.clear();
    saved = [];
    failReads = false;
    failWrites = false;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          theme: testTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: NotificationPreferencesSection(
                service: NotificationPreferencesService(
                  currentUserId: () => 'me',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows a switch for each kind, all on when nothing is saved', (
    tester,
  ) async {
    await show(tester);
    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList();
    expect(switches, hasLength(5));
    expect(switches.every((s) => s.value), isTrue);
    expect(
      find.textContaining('Push, email and SMS are not available'),
      findsOneWidget,
    );
  });

  testWidgets('saved choices are shown', (tester) async {
    saved = [
      {'category': 'payments', 'enabled': false},
    ];
    await show(tester);
    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList();
    expect(switches.where((s) => !s.value), hasLength(1));
    expect(find.text('Payments and contributions'), findsOneWidget);
  });

  testWidgets('switching one off saves it for the signed-in person only', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.byType(Switch).first);
    await settle(tester);
    final write = requests.lastWhere((r) => r.method == 'POST');
    final body = jsonDecode(write.body);
    final row = body is List ? body.single : body;
    expect(row['user_id'], 'me');
    expect(row['category'], 'events');
    expect(row['enabled'], false);
    expect(
      tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .first
          .value,
      isFalse,
    );
  });

  testWidgets('a refused save puts the switch back', (tester) async {
    await show(tester);
    failWrites = true;
    await tester.tap(find.byType(Switch).first);
    await settle(tester);
    expect(
      tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .first
          .value,
      isTrue,
    );
  });

  testWidgets('if the choices cannot be read it says so and can retry', (
    tester,
  ) async {
    failReads = true;
    await show(tester);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(
      find.text('Could not load your notification choices'),
      findsOneWidget,
    );
    failReads = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.byType(SwitchListTile), findsNWidgets(5));
  });

  testWidgets('dark mode: the notification choices has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
