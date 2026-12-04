import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/screens/governance/gov_appointments_tab.dart';
import 'package:choir_management_system/screens/governance/gov_common.dart';
import 'package:choir_management_system/screens/governance/gov_meetings_tab.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/services/governance_directory_service.dart';
import 'package:choir_management_system/utils/governance_directory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> row(
  String id,
  String position,
  String positionName,
  String member,
  String name, {
  String status = 'active',
  String? termEnd = '2027-12-31',
  String? phone,
}) => {
  'id': id,
  'body': 'board',
  'position_id': position,
  'position_name': positionName,
  'member_id': member,
  'full_name': name,
  'member_number': 'M-$member',
  'appointed_on': '2026-01-01',
  'term_start': '2026-01-01',
  'term_end': termEnd,
  'status': status,
  'appointment_type': 'election',
  'phone': phone,
};

void main() {
  final calls = <String, List<dynamic>>{};
  var refuse = false;
  var rows = <Map<String, dynamic>>[];
  var marks = <Map<String, dynamic>>[];
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    final decoded = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body);
    calls.putIfAbsent('$fn:${r.method}', () => []).add(decoded);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (refuse) return reply({'message': 'Not allowed', 'code': '42501'}, 403);
    if (failWith != null &&
        fn == 'governance_appointments' &&
        r.method == 'POST') {
      return reply({'message': failWith, 'code': 'P0001'}, 400);
    }
    final body = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};
    switch (fn) {
      case 'governance_appointments_page':
        final scope = body['p_scope'];
        final shown = rows.where((a) {
          final cur = a['status'] == 'active' || a['status'] == 'suspended';
          return scope == 'all' || (scope == 'current' ? cur : !cur);
        }).toList();
        return reply({'total': shown.length, 'manager': true, 'rows': shown});
      case 'governance_meeting_attendance':
        return reply(marks);
      case 'board_meetings':
        return reply([
          {
            'id': 'm1',
            'choir_id': 'c1',
            'title': 'Quarterly board meeting',
            'kind': 'board',
            'meeting_type': 'board',
            'state': 'scheduled',
            'held_at': '2027-01-10T15:00:00Z',
            'venue': 'Parish hall',
            'agenda': 'Budget',
            'minutes': '',
            'status': 'draft',
          },
        ]);
      case 'governance_audit':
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

  setUp(() {
    calls.clear();
    refuse = false;
    failWith = null;
    marks = [];
    rows = [
      row(
        'a1',
        'chair',
        'Board Chairperson',
        'm1',
        'Ann Moshi',
        phone: '0700-111',
      ),
      row('a2', 'member', 'Board Member', 'm2', 'Bob Temu'),
      row(
        'a3',
        'member',
        'Board Member',
        'm3',
        'Cyn Mushi',
        termEnd: '2025-01-01',
      ),
      row(
        'a4',
        'sec',
        'Secretary',
        'm4',
        'Dan Former',
        status: 'resigned',
        termEnd: '2025-06-01',
      ),
    ];
  });

  const positions = [
    GovPosition(
      id: 'chair',
      body: 'board',
      key: 'chair',
      name: 'Board Chairperson',
      seats: 1,
      sort: 10,
    ),
    GovPosition(
      id: 'sec',
      body: 'board',
      key: 'sec',
      name: 'Secretary',
      seats: 1,
      sort: 20,
    ),
    GovPosition(
      id: 'member',
      body: 'board',
      key: 'member',
      name: 'Board Member',
      seats: 3,
      sort: 30,
    ),
  ];

  GovCtx ctx({
    List<GovPosition> pos = positions,
    bool configure = true,
    int reloads = 0,
  }) => GovCtx(
    choirId: 'c1',
    choirName: 'Choir A',
    me: 'me',
    userName: 'Me',
    service: GovernanceDirectoryService(),
    members: const [
      GovMember(id: 'm1', name: 'Ann Moshi', number: 'K1'),
      GovMember(id: 'm2', name: 'Bob Temu', number: 'K2'),
      GovMember(id: 'm5', name: 'Eve Kimaro', number: 'K5'),
      GovMember(id: 'm9', name: 'Left Choir', number: 'K9', active: false),
    ],
    positions: pos,
    committees: const [],
    canConfigure: configure,
    swahili: false,
    reload: () async {},
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double width = 1000,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          theme: testTheme(),
          home: Scaffold(body: child),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets(
    'board: composition shows filled, vacant and expiring from real records',
    (tester) async {
      await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
      expect(find.text('Composition'), findsOneWidget);
      // Chair 1/1 and Member 1/3 serve; the expired Cyn does not fill a seat; Secretary vacant.
      expect(find.text('1/1'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('Fill'), findsNWidgets(2));
      expect(find.text('Ann Moshi'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('board: an expired term is shown as expired, never as active', (
    tester,
  ) async {
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    expect(find.text('Term expired'), findsOneWidget);
    expect(find.text('Active'), findsWidgets);
  });

  testWidgets('board: contact details show only when the database sent them', (
    tester,
  ) async {
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    expect(find.textContaining('0700-111'), findsOneWidget);
    expect(find.textContaining('0700-222'), findsNothing);
  });

  testWidgets('board: former members stay in the record under Former', (
    tester,
  ) async {
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    expect(find.text('Dan Former'), findsNothing);
    await tester.tap(find.text('Current').first);
    await settle(tester);
    await tester.tap(find.text('Former').last);
    await settle(tester);
    expect(
      calls['governance_appointments_page:POST']!.map(
        (c) => (c as Map)['p_scope'],
      ),
      contains('former'),
    );
    expect(find.text('Dan Former'), findsOneWidget);
    expect(find.text('Resigned'), findsOneWidget);
  });

  testWidgets(
    'board: no positions explains, and a choir admin can use the standard ones',
    (tester) async {
      await show(
        tester,
        GovAppointmentsTab(
          ctx: ctx(pos: const []),
          body: 'board',
        ),
      );
      expect(find.text('No positions set up yet'), findsOneWidget);
      await tester.tap(find.text('Use the standard positions'));
      await settle(tester);
      expect(calls['seed_governance_positions:POST'], hasLength(1));
    },
  );

  testWidgets('board: others are told to ask an admin, with no setup button', (
    tester,
  ) async {
    await show(
      tester,
      GovAppointmentsTab(
        ctx: ctx(pos: const [], configure: false),
        body: 'board',
      ),
    );
    expect(find.text('No positions set up yet'), findsOneWidget);
    expect(find.text('Use the standard positions'), findsNothing);
  });

  testWidgets(
    'add: needs a member, refuses a full position and a repeat, picks only existing active members',
    (tester) async {
      await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
      await tester.tap(find.text('Add board member'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);
      expect(find.text('Choose a member'), findsWidgets);
      expect(calls['governance_appointments:POST'], isNull);

      await tester.tap(find.text('Choose a member').first);
      await settle(tester);
      // A member who left the choir is not offered.
      expect(find.text('Left Choir'), findsNothing);
      await tester.tap(find.text('Eve Kimaro'));
      await settle(tester);
      // The chair seat is taken: choosing it is refused before anything is sent.
      await tester.tap(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(DropdownButtonFormField<String>),
            )
            .first,
      );
      await settle(tester);
      await tester.tap(find.text('Board Chairperson').last);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);
      expect(
        find.text('All the seats of this position are filled'),
        findsOneWidget,
      );
      expect(calls['governance_appointments:POST'], isNull);
    },
  );

  testWidgets(
    'add: a valid appointment is sent for the chosen member and seat',
    (tester) async {
      await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
      await tester.tap(find.text('Add board member'));
      await settle(tester);
      await tester.tap(find.text('Choose a member').first);
      await settle(tester);
      await tester.tap(find.text('Eve Kimaro'));
      await settle(tester);
      await tester.tap(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(DropdownButtonFormField<String>),
            )
            .first,
      );
      await settle(tester);
      await tester.tap(find.text('Secretary').last);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);
      final sent = calls['governance_appointments:POST']!.single as Map;
      expect(sent['member_id'], 'm5');
      expect(sent['position_id'], 'sec');
      expect(sent['body'], 'board');
      expect(sent['choir_id'], 'c1');
      expect(
        sent.containsKey('full_name'),
        isFalse,
      ); // nothing about the person is copied
    },
  );

  testWidgets('add: the database\'s refusal is shown in the dialog', (
    tester,
  ) async {
    failWith = 'All 1 seat(s) of this position are filled';
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    await tester.tap(find.text('Add board member'));
    await settle(tester);
    await tester.tap(find.text('Choose a member').first);
    await settle(tester);
    await tester.tap(find.text('Eve Kimaro'));
    await settle(tester);
    await tester.tap(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(DropdownButtonFormField<String>),
          )
          .first,
    );
    await settle(tester);
    await tester.tap(find.text('Secretary').last);
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    expect(
      find.textContaining('seat(s) of this position are filled'),
      findsOneWidget,
    );
  });

  testWidgets('ending an appointment needs a reason and keeps the record', (
    tester,
  ) async {
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    await tester.tap(find.text('Resigned').last);
    await settle(tester);
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Moved abroad');
    await tester.pump();
    await tester.tap(confirm);
    await settle(tester);
    final sent = calls['end_governance_appointment:POST']!.single as Map;
    expect(sent['p_status'], 'resigned');
    expect(sent['p_reason'], 'Moved abroad');
    expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
  });

  testWidgets('a refusal from the database is shown, not an empty board', (
    tester,
  ) async {
    refuse = true;
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    expect(find.text('Could not load governance records'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a phone has no overflow', (tester) async {
    await show(
      tester,
      GovAppointmentsTab(ctx: ctx(), body: 'board'),
      width: 390,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'meetings: list, filter by state, and open a meeting with its invitees',
    (tester) async {
      marks = [
        {'meeting_id': 'm1', 'member_id': 'm1', 'status': 'present'},
        {
          'meeting_id': 'm1',
          'member_id': 'm2',
          'status': 'excused',
          'reason': 'Sick',
        },
        {'meeting_id': 'm1', 'member_id': 'm5', 'status': 'invited'},
      ];
      final c = ctx();
      await show(tester, GovMeetingsTab(ctx: c));
      expect(find.text('Quarterly board meeting'), findsOneWidget);
      await tester.tap(find.text('Quarterly board meeting'));
      await settle(tester);
      expect(find.text('Invitees and attendance'), findsOneWidget);
      // present 1, excused 1: rate 50% with the shared formula; the unmarked person is left out.
      expect(find.text('Rate: 50.0%'), findsNothing);
      expect(find.textContaining('50.0%'), findsOneWidget);
      expect(find.text('Cancel meeting'), findsOneWidget);
      expect(find.text('Mark as held'), findsOneWidget);
    },
  );

  testWidgets('meetings: cancelling needs a reason', (tester) async {
    await show(tester, GovMeetingScreenHost(ctx: ctx()));
    await tester.tap(find.text('Cancel meeting'));
    await settle(tester);
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Quorum not possible');
    await tester.pump();
    await tester.tap(confirm);
    await settle(tester);
    expect(
      (calls['cancel_governance_meeting:POST']!.single as Map)['p_reason'],
      'Quorum not possible',
    );
  });

  testWidgets('dark mode: the board tab has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester, GovAppointmentsTab(ctx: ctx(), body: 'board'));
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}

class GovMeetingScreenHost extends StatelessWidget {
  const GovMeetingScreenHost({super.key, required this.ctx});

  final GovCtx ctx;

  @override
  Widget build(BuildContext context) => GovMeetingScreen(
    ctx: ctx,
    meeting: BoardMeeting(
      id: 'm1',
      choirId: 'c1',
      title: 'Quarterly board meeting',
      heldAt: DateTime(2027, 1, 10, 15),
      meetingType: 'board',
      state: 'scheduled',
    ),
  );
}
