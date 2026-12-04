import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/screens/members/members_list_screen.dart';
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
  var empty = false;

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
    if (fn == 'members_page') {
      if (refuse) {
        return reply({
          'message': 'Not allowed to see this choir\'s members',
          'code': '42501',
        }, 403);
      }
      if (fail) return reply({'message': 'down'}, 500);
      final q = (body['p_query'] as String?)?.toLowerCase();
      final all =
          [
                for (final n in ['Anna Moshi', 'Baraka Mushi', 'Cecilia Temu'])
                  {
                    'id': 'm-$n',
                    'member_id': 'KTB-${n[0]}',
                    'joined': '2026-02-01T00:00:00Z',
                    'status': n.startsWith('B') ? 'inactive' : 'active',
                    'role': 'choir',
                    'metadata': {'voice_part': 'alto'},
                    'full_name': n,
                    'phone': '0700-$n',
                  },
              ]
              .where(
                (m) =>
                    q == null || '${m['full_name']}'.toLowerCase().contains(q),
              )
              .toList();
      return reply({
        'total': empty ? 0 : all.length,
        'contact': true,
        'rows': empty ? [] : all,
      });
    }
    if (fn == 'members_summary') {
      return reply({
        'total': 3,
        'active': 2,
        'inactive': 1,
        'suspended': 0,
        'new': 1,
        'pending': 4,
      });
    }
    if (fn.startsWith('set_members')) {
      return reply((body['p_members'] as List).length);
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
    refuse = fail = empty = false;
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
    tester.view.physicalSize = Size(width, 2400);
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
          home: MembersListScreen(testChoirId: 'c1'),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows the real counts and a table on a wide screen', (
    tester,
  ) async {
    await open(tester);
    expect(
      find.text('Manage choir members and membership records.'),
      findsOneWidget,
    );
    expect(find.text('Total members'), findsOneWidget);
    expect(find.text('Join requests'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Anna Moshi'), findsOneWidget);
    expect(find.text('0700-Anna Moshi'), findsOneWidget);
    expect(find.text('Showing 1-3 of 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone gets cards with no overflow', (tester) async {
    await open(tester, width: 390);
    expect(find.byType(DataTable), findsNothing);
    expect(find.text('Cecilia Temu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('searching asks the database, after a pause', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'cec');
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls['members_page'], hasLength(1));
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(calls['members_page']!.last['p_query'], 'cec');
    expect(find.text('Cecilia Temu'), findsOneWidget);
    expect(find.text('Anna Moshi'), findsNothing);
  });

  testWidgets('tapping a card filters by that status in the database', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Inactive members'));
    await settle(tester);
    expect(calls['members_page']!.last['p_status'], 'inactive');
    expect(calls['members_page']!.last['p_offset'], 0);
  });

  testWidgets('a person who may not see members gets a clear refusal', (
    tester,
  ) async {
    refuse = true;
    await open(tester);
    expect(find.text('You cannot see this choir\'s members'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
  });

  testWidgets('a failed load shows an error with retry, not an empty list', (
    tester,
  ) async {
    fail = true;
    await open(tester);
    expect(find.text('Retry'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Anna Moshi'), findsOneWidget);
  });

  testWidgets('no members says so', (tester) async {
    empty = true;
    await open(tester);
    expect(find.byType(DataTable), findsNothing);
    expect(find.text('Showing 1-0 of 0'), findsNothing);
  });

  testWidgets('bulk status change names the count and needs a reason', (
    tester,
  ) async {
    await open(tester);
    final boxes = find.byType(Checkbox);
    await tester.tap(boxes.at(1));
    await tester.tap(boxes.at(2));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('Change status'));
    await settle(tester);
    expect(find.text('This will change 2 member(s).'), findsOneWidget);
    // Active is the default for these; choose Inactive: the reason is needed.
    await tester.tap(find.text('Inactive').last);
    await tester.pump();
    final update = find.widgetWithText(FilledButton, 'Update');
    expect(tester.widget<FilledButton>(update).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Moved away');
    await tester.pump();
    await tester.tap(update);
    await settle(tester);
    final sent = calls['set_members_status']!.single;
    expect((sent['p_members'] as List), hasLength(2));
    expect(sent['p_status'], 'inactive');
    expect(sent['p_reason'], 'Moved away');
  });

  testWidgets('dark mode: no text is hard to read', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
