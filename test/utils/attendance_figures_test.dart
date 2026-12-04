import 'package:choir_management_system/utils/attendance_figures.dart';
import 'package:choir_management_system/utils/dashboard_figures.dart';
import 'package:flutter_test/flutter_test.dart';

MemberPerformance person(
  String name, {
  int p = 0,
  int l = 0,
  int a = 0,
  int e = 0,
}) => MemberPerformance(
  id: name,
  name: name,
  memberId: 'ID-$name',
  counts: AttendanceCounts(present: p, late: l, absent: a, excused: e),
);

void main() {
  group('the rate', () {
    test('counts present and late over every mark, excused included', () {
      const c = AttendanceCounts(present: 6, late: 2, absent: 1, excused: 1);
      expect(c.total, 10);
      expect(c.rate, 80);
    });

    test('has no rate when nothing is recorded: not 0, not 100', () {
      expect(const AttendanceCounts().rate, isNull);
    });

    test('excused is in the total but kept apart from absent', () {
      const withExcused = AttendanceCounts(present: 8, excused: 2);
      const withAbsent = AttendanceCounts(present: 8, absent: 2);
      // The same rate, but kept apart so reports can tell them apart.
      expect(withExcused.rate, withAbsent.rate);
      expect(withExcused.absent, 0);
      expect(withExcused.excused, 2);
    });

    test('agrees with the dashboard\'s figures for the same marks', () {
      const mine = AttendanceCounts(present: 5, late: 3, absent: 2, excused: 4);
      const dash = AttendanceFigures(
        present: 5,
        late: 3,
        absent: 2,
        excused: 4,
      );
      expect(mine.rate, dash.rate);
    });

    test('adds up', () {
      final c =
          const AttendanceCounts(present: 1, absent: 2) +
          const AttendanceCounts(present: 3, excused: 1);
      expect(c.present, 4);
      expect(c.absent, 2);
      expect(c.excused, 1);
    });
  });

  group('periods', () {
    final wed = DateTime(2026, 12, 2, 15, 30); // a Wednesday

    test('today is one day', () {
      final s = periodSpan(AttendancePeriod.today, wed);
      expect(s.from, DateTime(2026, 12, 2));
      expect(s.to, DateTime(2026, 12, 2));
    });

    test('a week runs Monday to Sunday', () {
      final s = periodSpan(AttendancePeriod.week, wed);
      expect(s.from, DateTime(2026, 11, 30));
      expect(s.to, DateTime(2026, 12, 6));
    });

    test('this month and last month, across a year end', () {
      final m = periodSpan(AttendancePeriod.month, wed);
      expect(m.from, DateTime(2026, 12));
      expect(m.to, DateTime(2026, 12, 31));
      final jan = periodSpan(AttendancePeriod.lastMonth, DateTime(2027, 1, 15));
      expect(jan.from, DateTime(2026, 12));
      expect(jan.to, DateTime(2026, 12, 31));
      final feb = periodSpan(AttendancePeriod.month, DateTime(2028, 2, 10));
      expect(feb.to, DateTime(2028, 2, 29));
    });

    test('this year', () {
      final s = periodSpan(AttendancePeriod.year, wed);
      expect(s.from, DateTime(2026));
      expect(s.to, DateTime(2026, 12, 31));
    });

    test('a custom range given backwards is put right', () {
      final s = periodSpan(
        AttendancePeriod.custom,
        wed,
        customFrom: DateTime(2026, 5, 10),
        customTo: DateTime(2026, 5, 1),
      );
      expect(s.from, DateTime(2026, 5, 1));
      expect(s.to, DateTime(2026, 5, 10));
    });
  });

  group('member lists', () {
    test('only members with enough marks are ranked', () {
      final lists = memberLists([
        person('One mark', a: 1), // 0% of 1: must not be "lowest"
        person('Steady', p: 9, a: 1),
        person('Weak', p: 2, a: 6),
        person('Perfect', p: 4),
      ]);
      expect(lists.lowest.map((m) => m.name), ['Weak', 'Steady', 'Perfect']);
      expect(lists.highest.first.name, 'Perfect');
      expect(lists.tooFewMarks, 1);
      expect(lists.lowest.any((m) => m.name == 'One mark'), isFalse);
    });

    test('ties go to the member with more marks, then by name', () {
      final lists = memberLists([
        person('B', p: 3),
        person('A', p: 3),
        person('C', p: 6),
      ]);
      expect(lists.highest.map((m) => m.name), ['C', 'A', 'B']);
    });

    test('repeats, late and excused are listed by count', () {
      final lists = memberLists([
        person('Often absent', p: 1, a: 4),
        person('Twice absent', p: 8, a: 2),
        person('Always late', p: 1, l: 5),
        person('Away sick', p: 5, e: 2),
      ]);
      expect(lists.repeatedAbsences.map((m) => m.name), ['Often absent']);
      expect(lists.frequentLate.map((m) => m.name), ['Always late']);
      expect(lists.excused.map((m) => m.name), ['Away sick']);
    });
  });

  test('export tables show the same figures as the screen', () {
    final summary = AttendanceSummary(
      members: 20,
      sessions: 2,
      counts: const AttendanceCounts(
        present: 6,
        late: 2,
        absent: 1,
        excused: 1,
      ),
    );
    final sections = attendanceExportSections(
      choirName: 'Choir',
      periodLabel: 'Dec',
      summary: summary,
      sessions: [
        SessionRow(
          id: 's',
          title: 'Rehearsal',
          type: 'rehearsal',
          date: DateTime(2026, 12, 1),
          counts: const AttendanceCounts(
            present: 6,
            late: 2,
            absent: 1,
            excused: 1,
          ),
          recordedBy: 'Sec',
        ),
      ],
      members: [person('Ann', p: 3, e: 1)],
      t: (k) => k,
      date: (d) => 'D',
      exportedBy: 'Me',
      exportedAt: DateTime(2026, 12, 3),
    );
    final head = {for (final r in sections[0].rows) r[0]: r[1]};
    expect(head['atRate'], '80.0%');
    expect(head['atExcused'], '1');
    expect(sections[1].rows.single[7], '80.0%');
    expect(sections[2].rows.single[7], '75.0%');
  });
}
