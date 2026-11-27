import 'package:choir_management_system/models/contribution_schedule_model.dart';
import 'package:choir_management_system/utils/schedule_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('{month} and {year} are replaced in the title', () {
    expect(
      scheduleTitle('Dues {month} {year}', DateTime(2026, 12)),
      'Dues December 2026',
    );
    expect(scheduleTitle('{year} levy', DateTime(2027, 1)), '2027 levy');
  });

  test('a title without them gets the month and year added', () {
    expect(
      scheduleTitle('Monthly dues', DateTime(2026, 3)),
      'Monthly dues March 2026',
    );
    expect(
      scheduleTitle('  Monthly dues  ', DateTime(2026, 3)),
      'Monthly dues March 2026',
    );
  });

  test('before the first run, it starts at the start month', () {
    final p = periodsDue(
      start: DateTime(2026, 9, 14),
      lastPeriod: null,
      today: DateTime(2026, 11, 27),
    );
    expect(p, [DateTime(2026, 9), DateTime(2026, 10), DateTime(2026, 11)]);
  });

  test('after a run, only the months since are due', () {
    final p = periodsDue(
      start: DateTime(2026, 1),
      lastPeriod: DateTime(2026, 10),
      today: DateTime(2026, 11, 27),
    );
    expect(p, [DateTime(2026, 11)]);
  });

  test('nothing is due when the current month is already made', () {
    expect(
      periodsDue(
        start: DateTime(2026, 1),
        lastPeriod: DateTime(2026, 11),
        today: DateTime(2026, 11, 30),
      ),
      isEmpty,
    );
  });

  test('a start in the future creates nothing yet', () {
    expect(
      periodsDue(
        start: DateTime(2027, 2),
        lastPeriod: null,
        today: DateTime(2026, 11, 27),
      ),
      isEmpty,
    );
  });

  test('a long gap makes at most the last 12 months', () {
    final p = periodsDue(
      start: DateTime(2020, 1),
      lastPeriod: null,
      today: DateTime(2026, 11, 27),
    );
    expect(p, hasLength(12));
    expect(p.first, DateTime(2025, 12));
    expect(p.last, DateTime(2026, 11));
  });

  test('the year rolls over', () {
    final p = periodsDue(
      start: DateTime(2026, 11),
      lastPeriod: null,
      today: DateTime(2027, 1, 3),
    );
    expect(p, [DateTime(2026, 11), DateTime(2026, 12), DateTime(2027, 1)]);
  });

  test('the due date is the chosen day of the month', () {
    expect(scheduleDueDate(DateTime(2026, 12), 5), DateTime(2026, 12, 5));
  });

  test('a schedule is read as the database gave it', () {
    final s = ContributionSchedule.fromJson({
      'id': 's',
      'title': 'Dues',
      'amount': 5000,
      'currency': 'TZS',
      'due_day': 5,
      'start_month': '2026-09-01',
      'last_period': null,
      'active': true,
    });
    expect(s.lastPeriod, isNull);
    expect(s.amount, 5000);
    expect(s.dueDay, 5);
  });
}
