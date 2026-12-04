import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/screens/projects/project_extras.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String, List<dynamic>>{};
  var milestones = <Map<String, dynamic>>[];
  var tasks = <Map<String, dynamic>>[];
  var funding = <Map<String, dynamic>>[];
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    calls
        .putIfAbsent('$fn:${r.method}', () => [])
        .add(r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body));
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (failWith != null && r.method == 'POST' && fn.endsWith('_project')) {
      return reply({'message': failWith, 'code': '42501'}, 403);
    }
    switch (fn) {
      case 'project_milestones':
        return reply(milestones);
      case 'project_tasks':
        return reply(tasks);
      case 'project_funding':
        return reply(funding);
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
    failWith = null;
    milestones = [];
    tasks = [];
    funding = [];
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester,
    ProjectStatus status, {
    String me = 'approver',
    String creator = 'maker',
    bool manage = false,
    bool approve = true,
    double? target,
  }) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          theme: testTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProjectExtras(
                project: ProjectModel(
                  id: 'p1',
                  choirId: 'c1',
                  title: 'Keyboard',
                  status: status,
                  currency: 'TZS',
                  budget: 500000,
                  createdBy: creator,
                  objective: 'Buy one',
                  fundraisingTarget: target,
                ),
                expenses: const [],
                people: const {},
                userId: me,
                canManage: manage,
                canApprove: approve,
                canSeeMoney: manage || approve,
                canRecordMoney: manage,
                onChanged: () async {},
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('an approver sees review, approve and reject on a proposal', (
    tester,
  ) async {
    await open(tester, ProjectStatus.submitted);
    expect(find.text('Take for review'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Start project'), findsNothing);
  });

  testWidgets('you cannot decide on your own proposal', (tester) async {
    await open(tester, ProjectStatus.submitted, me: 'maker', creator: 'maker');
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Reject'), findsNothing);
    expect(
      find.text('You made this proposal, so someone else must decide on it.'),
      findsOneWidget,
    );
  });

  testWidgets('approving calls the database step', (tester) async {
    await open(tester, ProjectStatus.underReview);
    await tester.tap(find.text('Approve'));
    await settle(tester);
    expect(calls['decide_project:POST']!.single['p_approve'], true);
  });

  testWidgets('rejecting needs a reason first', (tester) async {
    await open(tester, ProjectStatus.submitted);
    await tester.tap(find.text('Reject'));
    await settle(tester);
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'No budget this year');
    await tester.pump();
    await tester.tap(confirm);
    await settle(tester);
    final sent = calls['decide_project:POST']!.single;
    expect(sent['p_approve'], false);
    expect(sent['p_note'], 'No budget this year');
  });

  testWidgets('a refusal from the database is shown', (tester) async {
    failWith = 'You cannot decide on your own proposal';
    await open(tester, ProjectStatus.underReview);
    await tester.tap(find.text('Approve'));
    await settle(tester);
    expect(find.text('You cannot decide on your own proposal'), findsOneWidget);
  });

  testWidgets('completing explains what is still open and needs a report', (
    tester,
  ) async {
    tasks = [
      {
        'id': 't1',
        'project_id': 'p1',
        'title': 'Order',
        'status': 'in_progress',
        'done': false,
      },
    ];
    milestones = [
      {'id': 'm1', 'project_id': 'p1', 'title': 'Delivered', 'achieved': false},
    ];
    await open(
      tester,
      ProjectStatus.active,
      me: 'boss',
      manage: true,
      approve: false,
    );
    expect(
      find.text('Still open: 1 task(s) and 1 milestone(s).'),
      findsOneWidget,
    );
    await tester.tap(find.text('Complete project'));
    await settle(tester);
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  });

  testWidgets('a manager starts an approved project', (tester) async {
    await open(
      tester,
      ProjectStatus.approved,
      me: 'boss',
      manage: true,
      approve: false,
    );
    await tester.tap(find.text('Start project'));
    await settle(tester);
    expect(calls['start_project:POST'], hasLength(1));
  });

  testWidgets(
    'finances are in the project\'s own currency, fundraising separate',
    (tester) async {
      funding = [
        {
          'id': 'f1',
          'project_id': 'p1',
          'amount': 100000,
          'currency': 'TZS',
          'received_on': '2026-12-01',
          'contributor': 'Ann',
        },
        {
          'id': 'f2',
          'project_id': 'p1',
          'amount': 5000,
          'currency': 'TZS',
          'received_on': '2026-12-02',
          'voided_at': '2026-12-03T00:00:00Z',
          'void_reason': 'typo',
        },
      ];
      await open(
        tester,
        ProjectStatus.active,
        me: 'boss',
        manage: true,
        approve: false,
        target: 400000,
      );
      expect(find.text('All amounts are in TZS.'), findsOneWidget);
      expect(
        find.text('TZS 100,000'),
        findsWidgets,
      ); // received excludes the voided record
      expect(find.text('Still needed'), findsOneWidget);
      expect(find.text('TZS 300,000'), findsWidgets);
      expect(find.textContaining('Voided: typo'), findsOneWidget);
      expect(find.text('Record funds received'), findsOneWidget);
    },
  );

  testWidgets('an ordinary member sees no workflow and no money', (
    tester,
  ) async {
    await open(tester, ProjectStatus.active, me: 'someone', approve: false);
    expect(find.text('Approval and status'), findsNothing);
    expect(find.text('Project finances'), findsNothing);
  });

  testWidgets('dark mode: the project panel has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await open(tester, ProjectStatus.submitted);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
