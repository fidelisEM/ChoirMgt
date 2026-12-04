import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/screens/attendance/attendance_screen.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String, List<Map<String, dynamic>>>{};
  var refuse = false;
  var fail = false;
  var none = false;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    final body = r.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(r.body) as Map<String, dynamic>;
    calls.putIfAbsent(fn, () => []).add(body);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (refuse && fn != 'attendance_period_summary') {
      return reply({
        'message': 'Not allowed to see this choir\'s attendance',
        'code': '42501',
      }, 403);
    }
    switch (fn) {
      case 'attendance_period_summary':
        return reply({
          'members': 25,
          'sessions': none ? 0 : 3,
          'present': none ? 0 : 40,
          'late': none ? 0 : 5,
          'absent': none ? 0 : 3,
          'excused': none ? 0 : 2,
        });
      case 'attendance_sessions_page':
        if (fail) return reply({'message': 'down'}, 500);
        final q = (body['p_query'] as String?)?.toLowerCase();
        final rows =
            [
                  for (final t in ['Sunday rehearsal', 'Easter Mass'])
                    {
                      'id': t,
                      'title': t,
                      'event_type': t.contains('Mass')
                          ? 'service'
                          : 'rehearsal',
                      'date': '2026-12-01',
                      'present': 10,
                      'late': 2,
                      'absent': 1,
                      'excused': 1,
                      'recorded_by': 'Secretary',
                    },
                ]
                .where(
                  (s) => q == null || '${s['title']}'.toLowerCase().contains(q),
                )
                .toList();
        return reply({
          'total': none ? 0 : rows.length,
          'rows': none ? [] : rows,
        });
      default:
        return reply({
          'weekly': none
              ? []
              : [
                  {
                    'week': '2026-11-30',
                    'present': 40,
                    'late': 5,
                    'absent': 3,
                    'excused': 2,
                  },
                ],
          'by_type': [
            {
              'event_type': 'rehearsal',
              'sessions': 2,
              'present': 30,
              'late': 3,
              'absent': 2,
              'excused': 1,
            },
          ],
          'members': [
            {
              'id': 'a',
              'name': 'Ann Moshi',
              'member_id': 'K1',
              'present': 1,
              'late': 0,
              'absent': 1,
              'excused': 0,
            },
            {
              'id': 'b',
              'name': 'Bob Temu',
              'member_id': 'K2',
              'present': 2,
              'late': 0,
              'absent': 6,
              'excused': 0,
            },
            {
              'id': 'c',
              'name': 'Cyn Mushi',
              'member_id': 'K3',
              'present': 9,
              'late': 0,
              'absent': 0,
              'excused': 1,
            },
          ],
        });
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

  Future<void> open(WidgetTester tester, {double width = 1280}) async {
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
          home: AttendanceScreen(testChoirId: 'c1'),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows real totals, with excused apart from absent', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Record and monitor choir attendance.'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.text('Excused'), findsWidgets);
    // (40+5) / (40+5+3+2) = 90%
    expect(find.text('90.0%'), findsWidgets);
    expect(find.text('Take attendance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lists sessions with who recorded them', (tester) async {
    await open(tester);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
    expect(find.text('Easter Mass'), findsOneWidget);
    expect(find.textContaining('Recorded by: Secretary'), findsWidgets);
    expect(find.text('2 session(s)'), findsOneWidget);
  });

  testWidgets('choosing a period asks the database for that period', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('This year'));
    await settle(tester);
    final last = calls['attendance_period_summary']!.last;
    expect(last['p_from'], matches(RegExp(r'^\d{4}-01-01$')));
    expect(last['p_to'], matches(RegExp(r'^\d{4}-12-31$')));
    expect(calls['attendance_sessions_page']!.last['p_offset'], 0);
    expect(calls['attendance_analytics'], isNotEmpty);
  });

  testWidgets('search waits, then asks the database', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'mass');
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls['attendance_sessions_page'], hasLength(1));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(calls['attendance_sessions_page']!.last['p_query'], 'mass');
    expect(find.text('Easter Mass'), findsOneWidget);
    expect(find.text('Sunday rehearsal'), findsNothing);
  });

  testWidgets('members with too few marks are not ranked lowest', (
    tester,
  ) async {
    await open(tester);
    // Ann has one absence in two marks: left out. Bob (25%) is lowest.
    expect(find.text('Bob Temu'), findsWidgets);
    expect(
      find.text('1 member(s) have too few marks to be ranked.'),
      findsWidgets,
    );
    expect(find.text('Repeated absences'), findsOneWidget);
  });

  testWidgets('a phone has no overflow', (tester) async {
    await open(tester, width: 390);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refusal is explained, not an empty history', (tester) async {
    refuse = true;
    await open(tester);
    expect(
      find.text('You cannot see this choir\'s attendance'),
      findsOneWidget,
    );
  });

  testWidgets('a failed load can be retried', (tester) async {
    fail = true;
    await open(tester);
    expect(find.text('Could not load attendance'), findsWidgets);
    fail = false;
    await tester.tap(find.text('Retry').first);
    await settle(tester);
    expect(find.text('Sunday rehearsal'), findsOneWidget);
  });

  testWidgets('no sessions: honest empty states, rate is a dash', (
    tester,
  ) async {
    none = true;
    await open(tester);
    expect(find.text('No attendance sessions in this period'), findsOneWidget);
    expect(find.text('No attendance recorded in this period'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
  });

  testWidgets(
    'with no choir chosen it lists the person\'s choirs to pick from',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1280, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final choirs = _Choirs([
        ChoirModel(
          id: 'c1',
          name: 'St Cecilia Choir',
          description: '',
          leaderId: 'l',
          adminId: 'a',
          createdAt: DateTime(2026),
        ),
        ChoirModel(
          id: 'c2',
          name: 'Youth Choir',
          description: '',
          leaderId: 'l',
          adminId: 'a',
          createdAt: DateTime(2026),
        ),
      ]);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AuthController()),
            ChangeNotifierProvider<ChoirController>.value(value: choirs),
            ChangeNotifierProvider(create: (_) => MyChoirPermissions()),
            ChangeNotifierProvider(create: (_) => LanguageController()),
          ],
          child: GetMaterialApp(theme: testTheme(), home: AttendanceScreen()),
        ),
      );
      await settle(tester);
      // No dropdown is promised: the choirs are right there to tap.
      expect(find.text('Choose one of your choirs below'), findsOneWidget);
      expect(find.text('St Cecilia Choir'), findsOneWidget);
      expect(find.text('Youth Choir'), findsOneWidget);

      await tester.tap(find.text('Youth Choir'));
      await settle(tester);
      expect(choirs.selectedChoir?.id, 'c2');
      expect(find.text('Choose one of your choirs below'), findsNothing);
    },
  );

  testWidgets('dark mode: no text is hard to read', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}

class _Choirs extends ChoirController {
  _Choirs(this._list);
  final List<ChoirModel> _list;
  ChoirModel? _sel;

  @override
  List<ChoirModel> get choirs => _list;
  @override
  ChoirModel? get selectedChoir => _sel;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> selectChoir(ChoirModel choir) async {
    _sel = choir;
    notifyListeners();
  }
}
