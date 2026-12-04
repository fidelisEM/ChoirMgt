import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/choir_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/screens/community/cm_common.dart';
import 'package:choir_management_system/screens/community/community_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    http.Response reply(Object o) => http.Response(
      jsonEncode(o),
      200,
      request: r,
      headers: {'content-type': 'application/json', 'content-range': '0-0/0'},
    );
    switch (fn) {
      case 'community_feed':
        return reply({'total': 0, 'rows': []});
      case 'community_announcements':
        return reply({'total': 0, 'leader': false, 'rows': []});
      case 'community_groups_list':
        return reply([]);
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

  Future<void> open(
    WidgetTester tester, {
    bool leader = false,
    bool moderator = false,
    double width = 1000,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 2000);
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
        child: MaterialApp(
          theme: testTheme(),
          home: CommunityScreen(
            testChoirId: 'c1',
            testUserId: 'me',
            testLeader: leader,
            testModerator: moderator,
            testMembers: const [CmMember(userId: 'u2', name: 'Bob')],
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('title, description and the tabs every member sees', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Community'), findsWidgets);
    expect(
      find.text('Connect, share and grow together as a choir community.'),
      findsOneWidget,
    );
    for (final t in [
      'Feed',
      'Announcements',
      'Prayer & Welfare',
      'Groups',
      'Guidelines',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Moderation'), findsNothing);
    expect(find.text('Activity'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('moderators also get Moderation; leaders also get Activity', (
    tester,
  ) async {
    await open(tester, moderator: true);
    expect(find.text('Moderation'), findsOneWidget);
    expect(find.text('Activity'), findsNothing);
  });

  testWidgets('leaders get Activity', (tester) async {
    await open(tester, leader: true, moderator: true);
    expect(find.text('Moderation'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
  });

  testWidgets(
    'the existing directory, gallery and certificates are still there',
    (tester) async {
      await open(tester);
      for (final t in ['Directory', 'Gallery', 'Certificates']) {
        expect(find.text(t), findsWidgets, reason: t);
      }
    },
  );

  testWidgets('a phone has no overflow', (tester) async {
    await open(tester, width: 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark mode: the community screen has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester, leader: true, moderator: true);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
