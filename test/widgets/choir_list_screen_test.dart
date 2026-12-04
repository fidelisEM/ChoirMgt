import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/screens/choirs/choir_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> choir(
  String id,
  String name, {
  String? acronym,
  int? number,
  String diocese = 'Moshi',
  String parish = 'Parish',
}) => {
  'id': id,
  'name': name,
  'description': '',
  'leader_id': 'boss',
  'admin_id': 'boss',
  'created_at': '2026-01-01T00:00:00Z',
  'is_active': true,
  'member_count': 12,
  'diocese': diocese,
  'parish': parish,
  'acronym': acronym,
  'choir_number': number,
};

/// A fake Supabase with three choirs: the person belongs to the first, has
/// asked to join the second, and could join the third.
class _Server {
  final asked = <http.Request>[];
  final choirs = [
    choir('a', 'Kwaya ya Mt. Gaspar', acronym: 'KMG', number: 1),
    choir('b', 'St Cecilia Choir', diocese: 'Arusha'),
    choir('c', 'Holy Family Choir', diocese: 'Arusha', parish: 'Sanawari'),
  ];
  List<Map<String, dynamic>> pending = [
    {
      'id': 'r-b',
      'choir_id': 'b',
      'user_id': 'me',
      'status': 'pending',
      'created_at': '2026-12-01T00:00:00Z',
      'users': <String, dynamic>{},
      'choirs': {'name': 'St Cecilia Choir'},
    },
  ];
  bool failing = false;
  int posts = 0;

  int count(String path, [String? method]) => asked
      .where(
        (r) =>
            r.url.path.endsWith(path) && (method == null || r.method == method),
      )
      .length;

  Future<http.Response> handle(http.Request request) async {
    asked.add(request);
    final path = request.url.path;
    final q = request.url.queryParameters;
    http.Response reply(Object body, {int status = 200}) => http.Response(
      request.method == 'HEAD' ? '' : jsonEncode(body),
      status,
      request: request,
      headers: {
        'content-type': 'application/json',
        'content-range': '0-0/${choirs.length}',
      },
    );
    if (failing && path.endsWith('/choirs') && request.method == 'GET') {
      return reply({'message': 'down'}, status: 500);
    }
    if (path.endsWith('/choirs')) {
      var list = [...choirs];
      final or = (q['or'] ?? '').toLowerCase();
      if (or.contains('*gaspar*')) {
        list = list
            .where((c) => '${c['name']}'.toLowerCase().contains('gaspar'))
            .toList();
      }
      final id = q['id'] ?? '';
      final listed = id.contains('(')
          ? id
                .substring(id.indexOf('(') + 1, id.lastIndexOf(')'))
                .split(',')
                .map((e) => e.replaceAll('"', ''))
                .toSet()
          : <String>{};
      bool has(Map c) => listed.contains(c['id']);
      if (id.startsWith('in.')) list = list.where(has).toList();
      if (id.startsWith('not.in.')) list = list.where((c) => !has(c)).toList();
      if (q['diocese'] != null) {
        final d = q['diocese']!.replaceFirst('eq.', '');
        list = list.where((c) => c['diocese'] == d).toList();
      }
      final offset = int.parse(q['offset'] ?? '0');
      final limit = int.parse(q['limit'] ?? '1000');
      return reply(list.skip(offset).take(limit).toList());
    }
    if (path.endsWith('/choir_members')) {
      return reply([
        {'choir_id': 'a', 'role': 'choir', 'status': 'active', 'metadata': {}},
      ]);
    }
    if (path.endsWith('/choir_join_requests')) {
      if (request.method == 'POST') {
        posts++;
        pending = [
          ...pending,
          {
            'id': 'r-c',
            'choir_id': 'c',
            'user_id': 'me',
            'status': 'pending',
            'created_at': '2026-12-03T00:00:00Z',
            'users': <String, dynamic>{},
            'choirs': {'name': 'Holy Family Choir'},
          },
        ];
        return reply([], status: 201);
      }
      if (request.method == 'PATCH') {
        pending = pending
            .where((r) => r['id'] == 'r-b' ? false : true)
            .toList();
        return reply([
          {'id': 'x'},
        ]);
      }
      return reply(pending);
    }
    return reply([]);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

void main() {
  final server = _Server();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server.handle),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(() {
    server
      ..asked.clear()
      ..failing = false
      ..posts = 0
      ..pending = [
        {
          'id': 'r-b',
          'choir_id': 'b',
          'user_id': 'me',
          'status': 'pending',
          'created_at': '2026-12-01T00:00:00Z',
          'users': <String, dynamic>{},
          'choirs': {'name': 'St Cecilia Choir'},
        },
      ];
  });

  Future<void> open(WidgetTester tester, {double width = 1280}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 2600);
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
          home: ChoirListScreen(testUserId: 'me'),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('lists the choirs with a summary that is really counted', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Choirs'), findsWidgets);
    expect(find.text('Discover and manage choirs.'), findsOneWidget);
    for (final name in [
      'Kwaya ya Mt. Gaspar',
      'St Cecilia Choir',
      'Holy Family Choir',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    // Registered 3, belongs to 1, waiting on 1: from the database.
    expect(find.text('Registered choirs'), findsOneWidget);
    expect(find.text('Choirs I belong to'), findsOneWidget);
    expect(find.text('My pending requests'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(server.count('/choirs', 'HEAD'), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each card offers only actions that fit', (tester) async {
    await open(tester);
    // Member of the first: open it, never ask to join.
    expect(find.text('Open choir dashboard'), findsOneWidget);
    expect(find.text('Member'), findsOneWidget);
    // Waiting on the second: cancel, not ask again.
    expect(find.text('Request pending'), findsOneWidget);
    expect(find.text('Cancel request'), findsOneWidget);
    // Only the third can be asked.
    expect(find.text('Request to join'), findsOneWidget);
    expect(find.text('Manage choir'), findsNothing);
    // Only people in a choir see its member count.
    expect(find.textContaining('members'), findsOneWidget);
    expect(find.text('Kwaya ya Mt. Gaspar'), findsOneWidget);
  });

  testWidgets('search is sent to the database and replaces the list', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'gaspar');
    // Nothing is asked until typing pauses.
    final before = server.count('/choirs', 'GET');
    await tester.pump(const Duration(milliseconds: 100));
    expect(server.count('/choirs', 'GET'), before);
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(
      server.asked
          .where((r) => r.url.path.endsWith('/choirs'))
          .last
          .url
          .queryParameters['or'],
      contains('name.ilike.*gaspar*'),
    );
    expect(find.text('Kwaya ya Mt. Gaspar'), findsOneWidget);
    expect(find.text('St Cecilia Choir'), findsNothing);
  });

  testWidgets('the filters ask the database for the right choirs', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('My choirs'));
    await settle(tester);
    expect(find.text('Kwaya ya Mt. Gaspar'), findsOneWidget);
    expect(find.text('St Cecilia Choir'), findsNothing);

    await tester.tap(find.text('Pending requests'));
    await settle(tester);
    expect(find.text('St Cecilia Choir'), findsOneWidget);
    expect(find.text('Holy Family Choir'), findsNothing);

    await tester.tap(find.text('Available to join'));
    await settle(tester);
    expect(find.text('Holy Family Choir'), findsOneWidget);
    expect(find.text('Kwaya ya Mt. Gaspar'), findsNothing);
    expect(find.text('St Cecilia Choir'), findsNothing);
  });

  testWidgets('a diocese filter narrows the list in the database', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Diocese').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arusha').last);
    await settle(tester);
    expect(find.text('Kwaya ya Mt. Gaspar'), findsNothing);
    expect(find.text('Holy Family Choir'), findsOneWidget);
    expect(find.text('Clear filters'), findsOneWidget);
  });

  testWidgets('asking to join sends one request and the card shows it', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Request to join'));
    await tester.pumpAndSettle();
    // The form says what is sent, and takes a message.
    expect(
      find.text('Sent with your request'),
      findsNothing,
    ); // no signed-in user here
    await tester.enterText(find.byType(TextField).last, 'I sing alto');
    await tester.tap(find.text('Send request'));
    await settle(tester);

    expect(server.posts, 1);
    // Both waiting choirs now show it; nothing offers to ask again.
    expect(find.text('Request pending'), findsNWidgets(2));
    expect(find.text('Request to join'), findsNothing);
    expect(find.text('Cancel request'), findsNWidgets(2));
  });

  testWidgets('a pending request can be cancelled', (tester) async {
    await open(tester);
    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel request'));
    await settle(tester);
    expect(server.count('/choir_join_requests', 'PATCH'), 1);
    expect(find.text('Request pending'), findsNothing);
    expect(find.text('Request to join'), findsNWidgets(2));
  });

  testWidgets('an unreadable list says so and can be retried', (tester) async {
    server.failing = true;
    await open(tester);
    expect(find.text('Choirs could not be loaded'), findsOneWidget);
    server.failing = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Kwaya ya Mt. Gaspar'), findsOneWidget);
  });

  testWidgets('no match is said, with the search kept', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'gaspar');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    await tester.tap(find.text('Pending requests'));
    await settle(tester);
    expect(find.text('No choir matches your search'), findsOneWidget);
  });

  for (final width in [390.0, 820.0, 1280.0]) {
    testWidgets('nothing overflows at $width px wide', (tester) async {
      await open(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('Kwaya ya Mt. Gaspar'), findsOneWidget);
    });
  }

  testWidgets('dark mode: no text is hard to read', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
