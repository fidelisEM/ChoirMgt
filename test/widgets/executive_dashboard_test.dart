import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/utils/contribution_summary.dart';
import 'package:choir_management_system/utils/dashboard_access.dart';
import 'package:choir_management_system/utils/dashboard_figures.dart';
import 'package:choir_management_system/widgets/dashboard/dash_panels.dart';
import 'package:choir_management_system/widgets/dashboard/executive_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime(2026, 12, 3, 10);

const staff = ChoirAccess(
  members: true,
  requests: true,
  attendance: true,
  finance: true,
  events: true,
);
const treasurer = ChoirAccess(finance: true, events: true);

AttendanceFigures attendance() => AttendanceFigures(
  present: 20,
  late: 3,
  absent: 4,
  excused: 5,
  weeks: const [
    WeekFigure(records: 0, attended: 0),
    WeekFigure(records: 8, attended: 6),
    WeekFigure(records: 8, attended: 7),
    WeekFigure(records: 8, attended: 5),
    WeekFigure(records: 8, attended: 8),
    WeekFigure(records: 8, attended: 7),
  ],
  recent: [
    SessionFigure(
      title: 'Sunday Mass',
      date: DateTime(2026, 11, 29),
      present: 8,
      late: 1,
      absent: 1,
      excused: 2,
    ),
  ],
);

DashboardFigures figures({
  Figure<MemberFigures>? members,
  Figure<int>? pending,
  Figure<AttendanceFigures>? attendanceFigure,
  Figure<Map<String, double>>? received,
  Figure<int>? upcoming,
  Figure<List<EventBrief>>? events,
  Figure<Map<String, ContributionTotals>>? obligations,
}) {
  return DashboardFigures(
    members:
        members ??
        const Figure.value(
          MemberFigures(
            total: 40,
            active: 35,
            newMembers: 3,
            voices: {'soprano': 12, 'alto': 9, 'tenor': 8, 'bass': 4, '': 2},
          ),
        ),
    pendingRequests: pending ?? const Figure.value(2),
    attendance: attendanceFigure ?? Figure.value(attendance()),
    received: received ?? const Figure.value({'TZS': 1500, 'KES': 50}),
    trend: Figure.value([
      for (var i = 0; i < 6; i++)
        MonthMoney(DateTime(2026, 7 + i), {'TZS': 100.0 * (i + 1), 'KES': 5}),
    ]),
    obligations:
        obligations ??
        const Figure.value({
          'TZS': ContributionTotals(due: 6000, paid: 4000),
          'USD': ContributionTotals(due: 40, paid: 10),
        }),
    recentPayments: Figure.value([
      PaymentBrief(
        amount: 500,
        currency: 'TZS',
        paidAt: DateTime(2026, 12, 1),
        description: 'Monthly',
      ),
    ]),
    upcomingEvents: upcoming ?? const Figure.value(2),
    nextEvents:
        events ??
        Figure.value([
          EventBrief(
            id: 'e1',
            choirId: 'c',
            title: 'Christmas Concert',
            startsAt: DateTime(2026, 12, 20, 18),
            venue: 'St Peter Cathedral',
            row: const {
              'ends_at': '2026-12-20T20:30:00',
              'event_categories': {'name': 'Concert'},
            },
          ),
        ]),
    activities: const [],
    activitiesFailed: false,
  );
}

Future<void> pump(
  WidgetTester tester, {
  double width = 1280,
  ChoirAccess access = staff,
  DashboardFigures? data,
  bool loading = false,
  List<DashActionItem> actions = const [],
  VoidCallback? onRetry,
  VoidCallback? onReports,
  VoidCallback? onCreate,
  PlatformFigures? platform,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = Size(width, 4200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => LanguageController(),
      child: MaterialApp(
        theme: testTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ExecutiveDashboard(
              name: 'Fidelis Momburi',
              roleLabel: 'Administrator',
              now: now,
              choirName: 'Kwaya ya Mt. Gaspar',
              access: access,
              figures: data ?? figures(),
              loading: loading,
              actions: actions,
              onRetry: onRetry,
              onOpenReports: onReports,
              onCreateEvent: onCreate,
              platform: platform,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('the header', () {
    testWidgets('greets the person by first name, with choir and date', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Good morning, Fidelis'), findsOneWidget);
      expect(find.text('Kwaya ya Mt. Gaspar'), findsOneWidget);
      expect(find.textContaining('3 December 2026'), findsOneWidget);
      expect(find.text('Administrator'), findsOneWidget);
    });
  });

  group('summary cards', () {
    testWidgets('an admin gets the five cards', (tester) async {
      await pump(tester);
      for (final label in [
        'Total members',
        'Active members',
        'Attendance rate',
        'Payments received',
        'Upcoming events',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('40'), findsWidgets); // the card and the section
      expect(find.text('35'), findsWidgets);
    });

    testWidgets('a treasurer gets money and events but no member cards', (
      tester,
    ) async {
      await pump(tester, access: treasurer);
      expect(find.text('Total members'), findsNothing);
      expect(find.text('Active members'), findsNothing);
      expect(find.text('Attendance rate'), findsNothing);
      expect(find.text('Membership overview'), findsNothing);
      expect(find.text('Financial overview'), findsOneWidget);
      expect(find.text('Upcoming events'), findsWidgets);
    });

    testWidgets('each currency has its own figure and none is added', (
      tester,
    ) async {
      await pump(tester, access: treasurer);
      expect(find.text('TZS 1,500'), findsWidgets);
      expect(find.text('KES 50'), findsWidgets);
      // The amounts of different currencies never appear as one total.
      expect(find.text('TZS 1,550'), findsNothing);
      expect(find.text('KES 1,550'), findsNothing);
      // Outstanding: TZS 6,000 due less 4,000 paid; USD 40 less 10.
      expect(find.text('TZS 2,000'), findsOneWidget);
      expect(find.text('USD 30'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget); // TZS collection performance
      expect(find.text('25%'), findsOneWidget); // USD
    });

    testWidgets('a real zero is shown as 0 and a missing figure as a dash', (
      tester,
    ) async {
      await pump(
        tester,
        data: figures(
          upcoming: const Figure.value(0),
          members: const Figure.unavailable(),
          received: const Figure.value({}),
        ),
      );
      expect(find.text('0'), findsWidgets); // events and payments: real zeros
      expect(find.text('—'), findsWidgets); // members could not be read
      expect(find.text('Could not be loaded'), findsWidgets);
    });

    testWidgets('while loading, no figure is shown', (tester) async {
      await pump(tester, loading: true);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      expect(find.text('40'), findsNothing);
      expect(find.text('TZS 1,500'), findsNothing);
    });
  });

  group('the sections', () {
    testWidgets('attendance counts excused apart from absent', (tester) async {
      await pump(tester);
      expect(find.text('Attendance overview'), findsOneWidget);
      expect(find.text('Excused'), findsOneWidget);
      expect(find.text('Absent'), findsOneWidget);
      expect(find.text('Last 30 days'), findsWidgets);
      expect(find.text('Sunday Mass'), findsOneWidget);
      // 23 of 32 attended.
      expect(find.text('72%'), findsWidgets);
    });

    testWidgets('membership shows the figures and the voice parts', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Membership overview'), findsOneWidget);
      expect(find.text('Total registered'), findsOneWidget);
      expect(find.text('Awaiting approval'), findsOneWidget);
      expect(find.text('Voice parts'), findsOneWidget);
      expect(find.text('Not set'), findsOneWidget);
    });

    testWidgets('events show title, date, time, venue and kind', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Christmas Concert'), findsOneWidget);
      expect(find.text('Concert'), findsOneWidget);
      expect(find.textContaining('18:00 – 20:30'), findsOneWidget);
      expect(find.textContaining('St Peter Cathedral'), findsOneWidget);
    });

    testWidgets('no attendance recorded is said, not drawn as zero', (
      tester,
    ) async {
      await pump(
        tester,
        data: figures(
          attendanceFigure: const Figure.value(AttendanceFigures()),
        ),
      );
      expect(
        find.text('No attendance recorded in this period'),
        findsOneWidget,
      );
    });

    testWidgets('no events is said', (tester) async {
      await pump(
        tester,
        data: figures(
          upcoming: const Figure.value(0),
          events: const Figure.value([]),
        ),
      );
      expect(find.text('No upcoming events'), findsOneWidget);
    });

    testWidgets('a section that could not be read offers a retry', (
      tester,
    ) async {
      var retried = 0;
      await pump(
        tester,
        data: figures(attendanceFigure: const Figure.unavailable()),
        onRetry: () => retried++,
      );
      expect(find.text('Could not be loaded'), findsWidgets);
      await tester.tap(find.text('Retry').first);
      expect(retried, 1);
    });

    testWidgets('only the Super Admin gets the platform overview', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Platform overview'), findsNothing);
      await pump(
        tester,
        platform: const PlatformFigures(
          choirs: Figure.value(12),
          users: Figure.value(340),
          newUsers: Figure.value(25),
          newChoirs: Figure.value(2),
          waitingChoirs: Figure.value(0),
        ),
      );
      expect(find.text('Platform overview'), findsOneWidget);
      expect(find.text('Registered choirs'), findsOneWidget);
      expect(find.text('340'), findsOneWidget);
      expect(find.text('0'), findsWidgets); // waiting: a real zero
    });
  });

  group('links follow permission', () {
    testWidgets('reports and new event appear only when allowed', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Financial reports'), findsNothing);
      expect(find.byTooltip('Create event'), findsNothing);
      await pump(tester, onReports: () {}, onCreate: () {});
      expect(find.text('Financial reports'), findsOneWidget);
      expect(find.byTooltip('Create event'), findsOneWidget);
    });

    testWidgets('every shortcut goes where it says', (tester) async {
      final went = <String>[];
      final items = [
        for (final a in DashAction.values)
          DashActionItem(
            icon: Icons.circle,
            label: a.name,
            onTap: () => went.add(a.name),
          ),
      ];
      await pump(tester, actions: items);
      for (final a in DashAction.values) {
        await tester.tap(find.text(a.name));
      }
      expect(went, [for (final a in DashAction.values) a.name]);
    });
  });

  group('layouts', () {
    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('nothing overflows at $width px wide', (tester) async {
        await pump(
          tester,
          width: width,
          platform: const PlatformFigures(
            choirs: Figure.value(12),
            users: Figure.value(340),
            newUsers: Figure.value(25),
            newChoirs: Figure.value(2),
            waitingChoirs: Figure.value(1),
          ),
          actions: [
            for (final a in DashAction.values)
              DashActionItem(icon: Icons.circle, label: a.name, onTap: () {}),
          ],
          onReports: () {},
          onCreate: () {},
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(DashMembershipPanel), findsOneWidget);
        expect(find.byType(DashFinancePanel), findsOneWidget);
      });
    }

    testWidgets('long names and many currencies still fit a phone', (
      tester,
    ) async {
      await pump(
        tester,
        width: 360,
        data: figures(
          received: const Figure.value({
            'TZS': 123456789,
            'KES': 9876543,
            'USD': 120000,
            'UGX': 55555555,
          }),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('dark mode: the dashboard has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await pump(tester);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
