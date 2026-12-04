import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/screens/projects/projects_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> proj(
  String id,
  String title,
  String status, {
  String currency = 'TZS',
  bool attention = false,
}) => {
  'id': id,
  'choir_id': 'c1',
  'code': 'PRJ-$id',
  'title': title,
  'status': status,
  'area': 'musical',
  'currency': currency,
  'progress': 40,
  'coordinator': 'Ann Moshi',
  'tasks_total': 4,
  'tasks_done': 2,
  'overdue_tasks': 0,
  'attention': attention,
  'budget': 500000,
  'received': 200000,
  'spent': 50000,
  'priority': 'normal',
};

void main() {
  final calls = <String, List<Map<String, dynamic>>>{};
  var refuse = false;
  var fail = false;
  var none = false;
  var leader = true;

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
      headers: {'content-type': 'application/json'},
    );
    if (refuse)
      return reply({
        'message': 'Not allowed to see this choir\'s projects',
        'code': '42501',
      }, 403);
    if (fn == 'projects_summary') {
      return reply({
        'total': 4,
        'proposed': 1,
        'approved': 0,
        'active': 2,
        'completed': 1,
        'cancelled': 0,
        'rejected': 0,
        'on_hold': 0,
        'attention': 1,
        'money': leader
            ? [
                {
                  'currency': 'TZS',
                  'budget': 1500000,
                  'received': 700000,
                  'spent': 250000,
                },
                {
                  'currency': 'USD',
                  'budget': 2000,
                  'received': 500,
                  'spent': 100,
                },
              ]
            : null,
      });
    }
    if (fn == 'projects_page') {
      if (fail) return reply({'message': 'down'}, 500);
      final q = (body['p_query'] as String?)?.toLowerCase();
      final rows =
          [
                proj('1', 'Buy a keyboard', 'active', attention: true),
                proj('2', 'Choir uniforms', 'submitted'),
                proj('3', 'Mission trip', 'completed', currency: 'USD'),
              ]
              .where(
                (p) =>
                    (body['p_status'] == null ||
                        p['status'] == body['p_status']) &&
                    (q == null || '${p['title']}'.toLowerCase().contains(q)) &&
                    (body['p_attention'] != true || p['attention'] == true),
              )
              .toList();
      return reply({'total': none ? 0 : rows.length, 'rows': none ? [] : rows});
    }
    return reply([]);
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
    leader = true;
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
    bool asLeader = true,
  }) async {
    leader = asLeader;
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
          home: ProjectsScreen(
            testChoirId: 'c1',
            testLeader: asLeader,
            testCanManage: asLeader,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows counts, description and project cards', (tester) async {
    await open(tester);
    expect(
      find.text('Plan, manage and monitor choir projects.'),
      findsOneWidget,
    );
    expect(find.text('Total projects'), findsOneWidget);
    expect(find.text('Proposed'), findsWidgets);
    expect(find.text('Needs attention'), findsWidgets);
    expect(find.text('Buy a keyboard'), findsOneWidget);
    expect(find.text('Choir uniforms'), findsOneWidget);
    expect(find.text('New project'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('money is shown per currency, never added together', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Money by currency'), findsOneWidget);
    expect(find.text('TZS 1,500,000'), findsOneWidget);
    expect(find.text('USD 2,000'), findsOneWidget);
    expect(find.text('TZS 450,000'), findsOneWidget); // 700,000 - 250,000
    expect(find.text('USD 400'), findsOneWidget);
    expect(find.textContaining('TZS 1,502,000'), findsNothing);
  });

  testWidgets('a member sees no money and no proposals card', (tester) async {
    await open(tester, asLeader: false);
    expect(find.text('Money by currency'), findsNothing);
    expect(find.text('Proposed'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Buy a keyboard'), findsOneWidget);
  });

  testWidgets('a card filters in the database', (tester) async {
    await open(tester);
    await tester.tap(find.text('Completed').first);
    await settle(tester);
    expect(calls['projects_page']!.last['p_status'], 'completed');
    expect(find.text('Mission trip'), findsOneWidget);
    expect(find.text('Buy a keyboard'), findsNothing);
  });

  testWidgets('the attention card asks for the attention list', (tester) async {
    await open(tester);
    await tester.tap(find.text('Needs attention').first);
    await settle(tester);
    expect(calls['projects_page']!.last['p_attention'], true);
    expect(find.text('Buy a keyboard'), findsOneWidget);
    expect(find.text('Choir uniforms'), findsNothing);
  });

  testWidgets('search waits, then asks the database', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'uniform');
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls['projects_page'], hasLength(1));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(calls['projects_page']!.last['p_query'], 'uniform');
    expect(find.text('Choir uniforms'), findsOneWidget);
    expect(find.text('Buy a keyboard'), findsNothing);
  });

  testWidgets('a phone has no overflow', (tester) async {
    await open(tester, width: 390);
    expect(find.text('Buy a keyboard'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refusal is explained', (tester) async {
    refuse = true;
    await open(tester);
    expect(find.text('You cannot see this choir\'s projects'), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    fail = true;
    await open(tester);
    expect(find.text('Could not load projects'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Buy a keyboard'), findsOneWidget);
  });

  testWidgets('no projects: an honest empty state', (tester) async {
    none = true;
    await open(tester);
    expect(find.text('Create a project to get started.'), findsOneWidget);
  });

  testWidgets('dark mode: no text is hard to read', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
