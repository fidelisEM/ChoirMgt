import 'package:choir_management_system/models/reminder_status.dart';
import 'package:flutter_test/flutter_test.dart';

ReminderStatus s(Map<String, dynamic> j) => ReminderStatus.fromJson({
  'cron_installed': true,
  'scheduled': true,
  'last_run': null,
  'last_status': '',
  'due_now': 0,
  'reminded_this_week': 0,
  ...j,
});

void main() {
  test('no scheduler means reminders only go with the button', () {
    expect(
      s({'cron_installed': false, 'scheduled': false}).state,
      ReminderState.unavailable,
    );
  });

  test('a scheduler with the job on is on, with it off is off', () {
    expect(s({}).state, ReminderState.on);
    expect(s({'scheduled': false}).state, ReminderState.off);
  });

  test('a run that did not succeed is flagged', () {
    expect(s({'last_status': 'failed'}).lastRunFailed, isTrue);
    expect(s({'last_status': 'succeeded'}).lastRunFailed, isFalse);
    expect(s({}).lastRunFailed, isFalse);
  });

  test('counts and the last run are read', () {
    final r = s({
      'last_run': '2026-11-27T06:00:00Z',
      'due_now': 3,
      'reminded_this_week': 5,
    });
    expect(r.dueNow, 3);
    expect(r.remindedThisWeek, 5);
    expect(r.lastRun, isNotNull);
  });
}
