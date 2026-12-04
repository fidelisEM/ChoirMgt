import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/auth_controller.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/screens/settings/choir_settings_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Auth extends AuthController {
  _Auth(this.id);
  final String id;
  @override
  UserModel? get currentUser => UserModel(
    id: id,
    email: 'x@y.z',
    fullName: 'X',
    phoneNumber: '',
    role: UserRole.choirMember,
    createdAt: DateTime(2026),
  );
}

void main() {
  final requests = <http.Request>[];
  Map<String, dynamic>? settingsRow;
  List<Map<String, dynamic>> templateRows = [];
  var failReads = false;
  var failWrites = false;

  Future<http.Response> server(http.Request r) async {
    requests.add(r);
    http.Response reply(Object? o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    final path = r.url.path;
    if (r.method == 'POST' && path.contains('/rpc/')) {
      return failWrites
          ? reply({'message': 'no', 'code': '42501'}, 403)
          : reply(null, 204);
    }
    if (failReads) return reply({'message': 'down'}, 500);
    if (path.endsWith('/choir_settings')) {
      return settingsRow == null ? reply([]) : reply([settingsRow]);
    }
    if (path.endsWith('/message_templates')) return reply(templateRows);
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
    requests.clear();
    settingsRow = null;
    templateRows = [];
    failReads = false;
    failWrites = false;
  });

  final choir = ChoirModel(
    id: 'c1',
    name: 'Choir',
    description: '',
    leaderId: 'leader',
    adminId: 'admin',
    createdAt: DateTime(2026),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    String me = 'leader',
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageController()),
          ChangeNotifierProvider<AuthController>(create: (_) => _Auth(me)),
        ],
        child: MaterialApp(theme: testTheme(), home: screen),
      ),
    );
    await settle(tester);
  }

  Map body(http.Request r) => jsonDecode(r.body) as Map;

  group('reminders', () {
    testWidgets('start from the defaults and show what was saved', (
      tester,
    ) async {
      settingsRow = {
        'choir_id': 'c1',
        'remind_events': false,
        'event_reminder_hours': 48,
      };
      await show(tester, ReminderSettingsScreen(choir: choir));
      final switches = tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .toList();
      expect(switches[0].value, isFalse);
      expect(switches[1].value, isTrue);
      // With events off the hour choice cannot be changed.
      expect(
        tester
            .widget<DropdownButton<int>>(find.byKey(const Key('eventHours')))
            .onChanged,
        isNull,
      );
    });

    testWidgets('saving sends every value through the database function', (
      tester,
    ) async {
      await show(tester, ReminderSettingsScreen(choir: choir));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
        reason: 'nothing to save yet',
      );
      await tester.tap(find.byType(Switch).at(1));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await settle(tester);
      final rpc = requests.lastWhere(
        (r) => r.url.path.endsWith('/rpc/save_choir_settings'),
      );
      expect(body(rpc), {
        'p_choir': 'c1',
        'p_grace_minutes': 15,
        'p_remind_events': true,
        'p_event_hours': 24,
        'p_remind_contributions': false,
        'p_contribution_days': 3,
      });
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
        reason: 'saved, so nothing left to save',
      );
    });

    testWidgets('a refused save keeps the change unsaved and says so', (
      tester,
    ) async {
      await show(tester, ReminderSettingsScreen(choir: choir));
      failWrites = true;
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await settle(tester);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      expect(find.text('Event saved'), findsNothing);
    });

    testWidgets('an ordinary member can see them but not change them', (
      tester,
    ) async {
      await show(tester, ReminderSettingsScreen(choir: choir), me: 'someone');
      expect(find.byType(FilledButton), findsNothing);
      for (final s in tester.widgetList<SwitchListTile>(
        find.byType(SwitchListTile),
      )) {
        expect(s.onChanged, isNull);
      }
      expect(
        find.textContaining('Only the choir admin or leader'),
        findsOneWidget,
      );
    });

    testWidgets('unreadable settings say so and can be retried', (
      tester,
    ) async {
      failReads = true;
      await show(tester, ReminderSettingsScreen(choir: choir));
      expect(find.text('Could not load the settings'), findsOneWidget);
      failReads = false;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(find.byType(SwitchListTile), findsNWidgets(2));
    });
  });

  group('attendance', () {
    testWidgets('the grace period is saved for the choir', (tester) async {
      settingsRow = {'choir_id': 'c1', 'grace_minutes': 20};
      await show(tester, AttendanceSettingsScreen(choir: choir));
      expect(find.text('20 minutes'), findsOneWidget);
      final slider = tester.widget<Slider>(find.byKey(const Key('grace')));
      slider.onChanged!(30);
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await settle(tester);
      final rpc = requests.lastWhere(
        (r) => r.url.path.endsWith('/rpc/save_choir_settings'),
      );
      expect(body(rpc)['p_grace_minutes'], 30);
    });
  });

  group('templates', () {
    testWidgets('built-in wording is shown, the choir\'s own marked', (
      tester,
    ) async {
      templateRows = [
        {'key': 'welcome', 'subject': 'Karibu', 'body': 'Karibu kwaya'},
      ];
      await show(tester, TemplatesScreen(choir: choir));
      expect(find.byType(Card), findsNWidgets(4));
      expect(find.text('Karibu'), findsOneWidget);
      expect(find.text('Your wording'), findsOneWidget);
      expect(find.text('Built in'), findsNWidgets(3));
    });

    testWidgets('editing saves the new wording; blank is not allowed', (
      tester,
    ) async {
      await show(tester, TemplatesScreen(choir: choir));
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('templateSubject')), '  ');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const Key('templateSubject')),
        ' Tonight ',
      );
      await tester.enterText(
        find.byKey(const Key('templateBody')),
        ' Be there ',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);
      final rpc = requests.lastWhere(
        (r) => r.url.path.endsWith('/rpc/save_message_template'),
      );
      expect(body(rpc), {
        'p_choir': 'c1',
        'p_key': 'event_reminder',
        'p_subject': 'Tonight',
        'p_body': 'Be there',
      });
    });

    testWidgets('a custom template can go back to the built-in wording', (
      tester,
    ) async {
      templateRows = [
        {'key': 'event_reminder', 'subject': 'Mine', 'body': 'Mine too'},
      ];
      await show(tester, TemplatesScreen(choir: choir));
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use built-in'));
      await settle(tester);
      final rpc = requests.lastWhere(
        (r) => r.url.path.endsWith('/rpc/reset_message_template'),
      );
      expect(body(rpc), {'p_choir': 'c1', 'p_key': 'event_reminder'});
    });

    testWidgets('an ordinary member cannot open the editor', (tester) async {
      await show(tester, TemplatesScreen(choir: choir), me: 'someone');
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  testWidgets('dark mode: the reminders screen has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester, ReminderSettingsScreen(choir: choir));
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  testWidgets('dark mode: the templates screen has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester, TemplatesScreen(choir: choir));
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
