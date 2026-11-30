import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/member_attendance_export.dart';
import 'package:flutter_test/flutter_test.dart';

AttendanceModel rec(
  String member,
  String session,
  DateTime day,
  AttendanceStatus s,
) => AttendanceModel(
  id: '$member-$session',
  sessionId: session,
  memberId: member,
  userId: 'u-$member',
  choirId: 'c',
  eventDate: day,
  status: s,
  recordedBy: 'x',
  recordedAt: day,
);

void main() {
  final records = [
    rec('a', 's1', DateTime(2026, 11, 2), AttendanceStatus.present),
    rec('b', 's1', DateTime(2026, 11, 2), AttendanceStatus.absent),
    rec('a', 's2', DateTime(2026, 11, 9), AttendanceStatus.late),
    rec('b', 's2', DateTime(2026, 11, 9), AttendanceStatus.present),
    rec('a', 's0', DateTime(2026, 9, 1), AttendanceStatus.present),
  ];
  const titles = {'s0': 'Old', 's1': 'Sunday Mass', 's2': 'Rehearsal'};

  test('an individual export has only that member and only the period', () {
    final lines = memberAttendanceLines(
      memberId: 'a',
      records: records,
      sessionTitles: titles,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );
    expect(lines.map((l) => l.event), ['Sunday Mass', 'Rehearsal']);
    expect(lines.map((l) => l.status), [
      AttendanceStatus.present,
      AttendanceStatus.late,
    ]);
  });

  test('another member never appears in it', () {
    final lines = memberAttendanceLines(
      memberId: 'a',
      records: records,
      sessionTitles: titles,
      from: DateTime(2020),
      to: DateTime(2030),
    );
    expect(lines, hasLength(3));
    final b = memberAttendanceLines(
      memberId: 'b',
      records: records,
      sessionTitles: titles,
      from: DateTime(2020),
      to: DateTime(2030),
    );
    expect(b, hasLength(2));
  });

  test('the last day of the period is included', () {
    final lines = memberAttendanceLines(
      memberId: 'a',
      records: [
        rec('a', 's1', DateTime(2026, 11, 30, 18), AttendanceStatus.present),
      ],
      sessionTitles: titles,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );
    expect(lines, hasLength(1));
  });

  test(
    'the sheet starts with who it is about, then event, date and status',
    () {
      final lines = memberAttendanceLines(
        memberId: 'a',
        records: records,
        sessionTitles: titles,
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 30),
      );
      final sheet = memberAttendanceSheet(
        memberName: 'Asha',
        registrationNumber: 'KTB-001-0004',
        choirName: 'Kwaya',
        lines: lines,
        statusLabel: (s) => s.name,
        headers: ['Event', 'Date', 'Status'],
        nameLabel: 'Name',
        idLabel: 'ID',
        choirLabel: 'Choir',
      );
      expect(sheet[0], ['Name', 'Asha']);
      expect(sheet[1], ['ID', 'KTB-001-0004']);
      expect(sheet[4], ['Event', 'Date', 'Status']);
      expect(sheet[5], ['Sunday Mass', '2026-11-02', 'present']);
      expect(sheet[6], ['Rehearsal', '2026-11-09', 'late']);
      expect(sheet, hasLength(7));
    },
  );
}
