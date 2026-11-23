import 'package:choir_management_system/models/activity_model.dart';
import 'package:choir_management_system/services/dashboard_service.dart';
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

void main() {
  test('adds members and events up, and the choirs that failed', () {
    final f = DashboardFigures.combine([
      const ChoirFigures(members: 12, upcomingEvents: 2),
      const ChoirFigures(members: 8, upcomingEvents: 1, failed: true),
      const ChoirFigures(),
    ]);
    expect(f.members, 20);
    expect(f.upcomingEvents, 3);
    expect(f.incompleteChoirs, 1);
  });

  test('attendance is the mean over choirs that have sessions only', () {
    final f = DashboardFigures.combine([
      const ChoirFigures(recentAttendance: 80),
      const ChoirFigures(recentAttendance: 60),
      const ChoirFigures(), // no sessions: left out, not counted as 0
    ]);
    expect(f.attendancePercent, 70);
  });

  test('no choir with sessions means no attendance figure', () {
    expect(
      DashboardFigures.combine([const ChoirFigures()]).attendancePercent,
      isNull,
    );
    expect(DashboardFigures.combine(const []).attendancePercent, isNull);
  });

  test('money is added per currency and never mixed', () {
    final f = DashboardFigures.combine([
      const ChoirFigures(received: {'TZS': 1000, 'KES': 50}),
      const ChoirFigures(received: {'TZS': 500}),
    ]);
    expect(f.received, {'TZS': 1500.0, 'KES': 50.0});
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
}
