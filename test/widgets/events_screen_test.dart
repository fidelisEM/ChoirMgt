import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/screens/events/events_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> ev(
  String id,
  String title,
  String phase, {
  String venue = 'Parish hall',
  String starts = '2026-12-10T15:00:00Z',
}) => {
  'id': id,
  'choir_id': 'c1',
  'title': title,
  'venue': venue,
  'starts_at': starts,
  'ends_at': '2026-12-10T17:00:00Z',
  'status': phase == 'cancelled' ? 'cancelled' : 'published',
  'phase': phase,
  'creator_name': 'Secretary',
  'going': 3,
  'event_categories': {
    'id': 'k1',
    'key': 'rehearsal',
    'name': 'Rehearsal',
    'color': '#6366F1',
  },
};

void main() {
  final calls = <String, List<Map<String, dynamic>>>{};
  var refuse = false;
  var fail = false;
  var none = false;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    Map<String, dynamic> body = {};
    if (r.body.isNotEmpty) {
      final d = jsonDecode(r.body);
      if (d is Map<String, dynamic>) body = d;
    }
    calls.putIfAbsent(fn, () => []).add(body);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json', 'content-range': '0-0/0'},
    );
    switch (fn) {
      case 'events_summary':
        if (refuse)
          return reply({
            'message': 'Not allowed to see this choir\'s events',
            'code': '42501',
          }, 403);
        return reply({
          'total': 4,
          'upcoming': 2,
          'ongoing': 1,
          'completed': 1,
          'cancelled': 0,
          'draft': 0,
        });
      case 'events_page':
        if (refuse)
          return reply({
            'message': 'Not allowed to see this choir\'s events',
            'code': '42501',
          }, 403);
        if (fail) return reply({'message': 'down'}, 500);
        final q = (body['p_query'] as String?)?.toLowerCase();
        final rows =
            [
                  ev('1', 'Sunday rehearsal', 'upcoming'),
                  ev('2', 'Easter concert', 'upcoming', venue: 'Cathedral'),
                  ev('3', 'Retreat', 'ongoing'),
                ]
                .where(
                  (e) =>
                      (body['p_phase'] == null ||
                          e['phase'] == body['p_phase']) &&
                      (q == null || '${e['title']}'.toLowerCase().contains(q)),
                )
                .toList();
        return reply({
          'total': none ? 0 : rows.length,
          'rows': none ? [] : rows,
        });
      case 'event_categories':
        return reply([
          {
            'id': 'k1',
            'choir_id': null,
            'key': 'rehearsal',
            'name': 'Rehearsal',
            'color': '#6366F1',
            'registration_default': false,
          },
        ]);
      default:
        return reply([]);
    }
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
    calls.clear();
    refuse = fail = none = false;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    double width = 1280,
    bool manage = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthController()),
          ChangeNotifierProvider(create: (_) => ChoirController()),
          ChangeNotifierProvider(create: (_) => MyChoirPermissions()),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: GetMaterialApp(
          theme: testTheme(),
          home: EventsScreen(
            testChoirId: 'c1',
            testUserId: 'me',
            testCanManage: manage,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows real counts, the description and the list', (
    tester,
  ) async {
    await open(tester);
    expect(
      find.text('Plan, organize and manage choir activities.'),
      findsOneWidget,
    );
    expect(find.text('Total events'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Ongoing'), findsWidgets);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
    expect(find.text('Easter concert'), findsOneWidget);
    expect(find.text('New event'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the create button is for organisers only', (tester) async {
    await open(tester, manage: false);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
  });

  testWidgets('tapping a card filters in the database', (tester) async {
    await open(tester);
    await tester.tap(find.text('Ongoing').first);
    await settle(tester);
    expect(calls['events_page']!.last['p_phase'], 'ongoing');
    expect(find.text('Retreat'), findsOneWidget);
    expect(find.text('Sunday rehearsal'), findsNothing);
  });

  testWidgets('search waits, then asks the database', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'easter');
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls['events_page'], hasLength(1));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(calls['events_page']!.last['p_query'], 'easter');
    expect(find.text('Easter concert'), findsOneWidget);
    expect(find.text('Sunday rehearsal'), findsNothing);
  });

  testWidgets('the calendar asks for just the days it shows', (tester) async {
    await open(tester);
    await tester.tap(find.text('Month'));
    await settle(tester);
    final p = calls['events_page']!.last;
    expect(p['p_from'], isNotNull);
    expect(p['p_to'], isNotNull);
    expect(p['p_limit'], 200);
    final before = calls['events_page']!.length;
    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await settle(tester);
    expect(calls['events_page']!.length, greaterThan(before));
    await tester.tap(find.text('Week'));
    await settle(tester);
    await tester.tap(find.text('Day'));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone has no overflow', (tester) async {
    await open(tester, width: 390);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refusal is explained', (tester) async {
    refuse = true;
    await open(tester);
    expect(find.text('You cannot see this choir\'s events'), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    fail = true;
    await open(tester);
    expect(find.text('Could not load events'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
  });

  testWidgets('no events: an honest empty state', (tester) async {
    none = true;
    await open(tester);
    expect(find.text('Create an event to get started.'), findsOneWidget);
  });

  testWidgets('dark mode: no text is hard to read', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
