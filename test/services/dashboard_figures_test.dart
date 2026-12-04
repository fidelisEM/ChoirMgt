import 'package:choir_management_system/models/activity_model.dart';
import 'package:choir_management_system/services/dashboard_service.dart';
import 'package:choir_management_system/utils/contribution_summary.dart';
import 'package:flutter_test/flutter_test.dart';

ActivityModel activity(String id, DateTime at) => ActivityModel(
  id: id,
  choirId: 'c',
  userId: '',
  type: ActivityType.eventCreated,
  title: 'dashAct_event',
  description: id,
  timestamp: at,
);

Figure<MemberFigures> members(int total, int active) =>
    Figure.value(MemberFigures(total: total, active: active));

void main() {
  group('unavailable, zero and hidden are three different things', () {
    test('a real zero stays a zero', () {
      final f = DashboardFigures.combine([
        const ChoirFigures(upcomingEvents: Figure.value(0)),
      ]);
      expect(f.upcomingEvents.value, 0);
      expect(f.upcomingEvents.unavailable, isFalse);
    });

    test('one choir that could not be read makes the total unavailable', () {
      final f = DashboardFigures.combine([
        ChoirFigures(members: members(12, 10)),
        const ChoirFigures(members: Figure.unavailable()),
      ]);
      expect(f.members.value, isNull);
      expect(f.members.unavailable, isTrue);
    });

    test('a figure nobody may see is hidden, not zero or unavailable', () {
      final f = DashboardFigures.combine([
        const ChoirFigures(),
        const ChoirFigures(),
      ]);
      expect(f.members.visible, isFalse);
      expect(f.members.unavailable, isFalse);
      expect(f.received.visible, isFalse);
    });

    test('choirs where it is hidden are left out of the total', () {
      final f = DashboardFigures.combine([
        ChoirFigures(members: members(12, 10)),
        const ChoirFigures(), // may not see members here
        ChoirFigures(members: members(8, 8)),
      ]);
      expect(f.members.value!.total, 20);
      expect(f.members.value!.active, 18);
    });

    test('no choirs at all means nothing is shown', () {
      final f = DashboardFigures.combine(const []);
      expect(f.attendance.visible, isFalse);
      expect(f.activities, isEmpty);
    });
  });

  group('members', () {
    test('adds registered, active and voice parts across choirs', () {
      final f = DashboardFigures.combine([
        const ChoirFigures(
          members: Figure.value(
            MemberFigures(
              total: 10,
              active: 8,
              newMembers: 2,
              voices: {'soprano': 5, '': 3},
            ),
          ),
        ),
        const ChoirFigures(
          members: Figure.value(
            MemberFigures(
              total: 4,
              active: 4,
              newMembers: 1,
              voices: {'soprano': 1, 'bass': 3},
            ),
          ),
        ),
      ]).members.value!;
      expect(f.total, 14);
      expect(f.active, 12);
      expect(f.inactive, 2);
      expect(f.newMembers, 3);
      expect(f.voices, {'soprano': 6, '': 3, 'bass': 3});
    });

    test('counts only active people, new ones and voice parts from rows', () {
      final now = DateTime(2026, 12, 3);
      final m = DashboardService.membersFromRows([
        {
          'status': 'active',
          'join_date': '2026-12-01T00:00:00Z',
          'metadata': {'voice_part': 'alto'},
        },
        {'status': 'active', 'join_date': '2025-01-01', 'metadata': {}},
        {'status': 'inactive', 'join_date': '2026-12-02', 'metadata': null},
        {
          'status': 'active',
          'join_date': '2020-01-01',
          'metadata': {'voice_part': 'not-a-part'},
        },
      ], now);
      expect(m.total, 4);
      expect(m.active, 3);
      expect(m.inactive, 1);
      expect(m.newMembers, 1);
      // An unknown or missing voice part is "not set", not a guess.
      expect(m.voices, {'alto': 1, '': 2});
    });
  });

  group('attendance', () {
    final today = DateTime(2026, 12, 3);
    Map<String, dynamic> rec(String status, int daysAgo, {String id = 's1'}) {
      final d = today.subtract(Duration(days: daysAgo));
      return {
        'status': status,
        'session_id': id,
        'attendance_sessions': {
          'title': 'Mass $id',
          'date':
              '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
        },
      };
    }

    test('excused is counted apart and is not an absence', () {
      final a = DashboardService.attendanceFromRows([
        rec('present', 1),
        rec('late', 1),
        rec('absent', 1),
        rec('excused', 1),
        rec('excused', 2),
      ], today);
      expect([a.present, a.late, a.absent, a.excused], [1, 1, 1, 2]);
      // Present and late over every record: 2 of 5.
      expect(a.rate, closeTo(40, 0.001));
    });

    test('only the last 30 days count, but weeks reach back six', () {
      final a = DashboardService.attendanceFromRows([
        rec('present', 5),
        rec('present', 29),
        rec('absent', 35), // outside 30 days, inside six weeks
        rec('present', 50), // outside six weeks
        rec('present', -3), // a session still to come
      ], today);
      expect(a.total, 2);
      expect(a.weeks.fold<int>(0, (n, w) => n + w.records), 3);
      expect(a.weeks.length, DashboardService.trendWeeks);
    });

    test('nothing recorded is no rate, not zero', () {
      final a = DashboardService.attendanceFromRows(const [], today);
      expect(a.total, 0);
      expect(a.rate, isNull);
      expect(a.weeks.every((w) => w.rate == null), isTrue);
    });

    test('lists the newest sessions with their own counts', () {
      final a = DashboardService.attendanceFromRows([
        rec('present', 10, id: 'old'),
        rec('present', 2, id: 'new'),
        rec('excused', 2, id: 'new'),
      ], today);
      expect(a.recent.first.title, 'Mass new');
      expect(a.recent.first.present, 1);
      expect(a.recent.first.excused, 1);
      expect(a.recent.first.rate, 50);
      expect(a.recent.last.title, 'Mass old');
    });

    test('adds up across choirs, week by week', () {
      final one = DashboardService.attendanceFromRows([
        rec('present', 1),
      ], today);
      final two = DashboardService.attendanceFromRows([
        rec('absent', 1),
      ], today);
      final both = DashboardFigures.combine([
        ChoirFigures(attendance: Figure.value(one)),
        ChoirFigures(attendance: Figure.value(two)),
      ]).attendance.value!;
      expect(both.total, 2);
      expect(both.rate, 50);
      expect(both.weeks.last.records, 2);
    });
  });

  group('money is never mixed across currencies', () {
    test('adds per currency, per month and per obligation', () {
      final f = DashboardFigures.combine([
        ChoirFigures(
          received: const Figure.value({'TZS': 1000, 'KES': 50}),
          trend: Figure.value([
            MonthMoney(DateTime(2026, 11), const {'TZS': 600, 'KES': 20}),
            MonthMoney(DateTime(2026, 12), const {'TZS': 400, 'KES': 30}),
          ]),
          obligations: const Figure.value({
            'TZS': ContributionTotals(due: 5000, paid: 3000),
          }),
        ),
        ChoirFigures(
          received: const Figure.value({'TZS': 500}),
          trend: Figure.value([
            MonthMoney(DateTime(2026, 12), const {'TZS': 100, 'USD': 9}),
          ]),
          obligations: const Figure.value({
            'TZS': ContributionTotals(due: 1000, paid: 1000),
            'USD': ContributionTotals(due: 40, paid: 10),
          }),
        ),
      ]);
      expect(f.received.value, {'TZS': 1500.0, 'KES': 50.0});
      final december = f.trend.value!.last;
      expect(december.byCurrency, {'TZS': 500.0, 'KES': 30.0, 'USD': 9.0});
      expect(f.trend.value!.first.byCurrency, {'TZS': 600.0, 'KES': 20.0});
      final tzs = f.obligations.value!['TZS']!;
      expect([tzs.due, tzs.paid, tzs.outstanding], [6000, 4000, 2000]);
      expect(f.obligations.value!['USD']!.outstanding, 30);
    });
  });

  group('events and recent activity', () {
    test('adds events up and keeps the soonest first', () {
      EventBrief event(String id, int day) => EventBrief(
        id: id,
        choirId: 'c',
        title: id,
        startsAt: DateTime(2026, 12, day),
        venue: '',
        row: const {},
      );
      final f = DashboardFigures.combine([
        ChoirFigures(
          upcomingEvents: const Figure.value(2),
          nextEvents: Figure.value([event('b', 9), event('d', 20)]),
        ),
        ChoirFigures(
          upcomingEvents: const Figure.value(1),
          nextEvents: Figure.value([event('a', 5)]),
        ),
      ], eventLimit: 2);
      expect(f.upcomingEvents.value, 3);
      expect([for (final e in f.nextEvents.value!) e.id], ['a', 'b']);
    });

    test('keeps the ten newest activities across all choirs', () {
      final base = DateTime(2026, 11, 1);
      final f = DashboardFigures.combine([
        ChoirFigures(
          activities: [
            for (var i = 0; i < 8; i++)
              activity('a$i', base.add(Duration(days: i))),
          ],
        ),
        ChoirFigures(
          activities: [
            for (var i = 0; i < 8; i++)
              activity('b$i', base.add(Duration(days: i, hours: 1))),
          ],
        ),
      ]);
      expect(f.activities.length, 10);
      expect(f.activities.first.description, 'b7');
      expect(
        f.activities.last.timestamp.isBefore(f.activities.first.timestamp),
        isTrue,
      );
    });

    test('says when some activity could not be read', () {
      final f = DashboardFigures.combine([
        const ChoirFigures(activitiesFailed: true),
      ]);
      expect(f.activitiesFailed, isTrue);
      expect(f.activities, isEmpty);
    });
  });
}
