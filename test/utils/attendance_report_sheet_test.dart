import 'package:choir_management_system/utils/attendance_report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

String t(String k) => k;

void main() {
  test('the summary carries the session count and the average rate', () {
    final s = attendanceReportSections(
      totalSessions: 12,
      avgAttendanceRate: 87.4,
      eventTypeBreakdown: {},
      sessions: [],
      members: [],
      t: t,
    );
    expect(s.single.rows, [
      ['attRptSessions', '12'],
      ['reportAttendanceRateLabel', '87%'],
    ]);
  });

  test('event types use their own translated name, not the raw key', () {
    final s = attendanceReportSections(
      totalSessions: 2,
      avgAttendanceRate: 90,
      eventTypeBreakdown: {'rehearsal': 8, 'service': 4},
      sessions: [],
      members: [],
      t: t,
    );
    final byType = s.firstWhere((x) => x.title == 'attRptEventType');
    expect(byType.rows, [
      ['attType_rehearsal', '8'],
      ['attType_service', '4'],
    ]);
  });

  test(
    'each member row keeps present, late, absent, excused and rate apart',
    () {
      final s = attendanceReportSections(
        totalSessions: 1,
        avgAttendanceRate: 0,
        eventTypeBreakdown: {},
        sessions: [],
        members: [
          {
            'name': 'Baraka',
            'registration': 'CH-002',
            'present': '8',
            'late': '1',
            'absent': '2',
            'excused': '3',
            'rate': '82%',
          },
        ],
        t: t,
      );
      final members = s.firstWhere((x) => x.title == 'members');
      expect(members.rows.single, [
        'Baraka',
        'CH-002',
        '8',
        '1',
        '2',
        '3',
        '82%',
      ]);
    },
  );

  test('empty breakdowns and lists are left out, not shown blank', () {
    final s = attendanceReportSections(
      totalSessions: 0,
      avgAttendanceRate: 0,
      eventTypeBreakdown: {},
      sessions: [],
      members: [],
      t: t,
    );
    expect(s, hasLength(1));
  });
}
