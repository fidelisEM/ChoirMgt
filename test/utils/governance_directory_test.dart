import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/governance_directory.dart';
import 'package:choir_management_system/utils/treasurer_report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

GovPosition pos(
  String id,
  String name, {
  int? seats = 1,
  int sort = 10,
  bool active = true,
}) => GovPosition(
  id: id,
  body: 'board',
  key: id,
  name: name,
  nameSw: '$name SW',
  seats: seats,
  sort: sort,
  active: active,
);

GovAppointment appt(
  String id,
  String position,
  String member, {
  String status = 'active',
  DateTime? end,
  DateTime? start,
  String body = 'board',
  String? committee,
  String? phone,
}) => GovAppointment.fromJson({
  'id': id,
  'body': body,
  'committee_id': committee,
  'position_id': position,
  'position_name': position,
  'member_id': member,
  'full_name': 'Person $member',
  'member_number': 'M$member',
  'appointed_on': '2026-01-01',
  'term_start': (start ?? DateTime(2026, 1, 1)).toIso8601String(),
  'term_end': end?.toIso8601String(),
  'status': status,
  'phone': phone,
});

void main() {
  final now = DateTime(2026, 12, 4);

  group('terms', () {
    test('active with a future end is serving', () {
      final a = appt('1', 'chair', 'a', end: DateTime(2027, 6, 1));
      expect(a.isServing(now), isTrue);
      expect(a.isExpired(now), isFalse);
      expect(a.phase(now), 'active');
    });

    test('active whose term ran out is expired, not silently active', () {
      final a = appt('1', 'chair', 'a', end: DateTime(2026, 6, 1));
      expect(a.isExpired(now), isTrue);
      expect(a.isServing(now), isFalse);
      expect(a.phase(now), 'expired');
    });

    test('no end date never expires', () {
      expect(appt('1', 'chair', 'a').isExpired(now), isFalse);
    });

    test('ending today is still serving; ending yesterday is not', () {
      expect(
        appt('1', 'c', 'a', end: DateTime(2026, 12, 4)).isExpired(now),
        isFalse,
      );
      expect(
        appt('1', 'c', 'a', end: DateTime(2026, 12, 3)).isExpired(now),
        isTrue,
      );
    });

    test('expiring soon is within 90 days and only for those serving', () {
      expect(
        appt('1', 'c', 'a', end: DateTime(2027, 1, 15)).expiresSoon(now),
        isTrue,
      );
      expect(
        appt('1', 'c', 'a', end: DateTime(2027, 9, 1)).expiresSoon(now),
        isFalse,
      );
      expect(
        appt('1', 'c', 'a', end: DateTime(2026, 6, 1)).expiresSoon(now),
        isFalse,
      );
    });

    test('ended appointments keep their status and are not current', () {
      final a = appt('1', 'c', 'a', status: 'resigned');
      expect(a.isCurrent, isFalse);
      expect(a.phase(now), 'resigned');
      expect(appt('1', 'c', 'a', status: 'suspended').isCurrent, isTrue);
    });
  });

  group('composition', () {
    final positions = [
      pos('chair', 'Chairperson', sort: 10),
      pos('sec', 'Secretary', sort: 20),
      pos('member', 'Board Member', seats: 3, sort: 30),
      pos('off', 'Retired post', active: false),
    ];

    test('counts filled and vacant seats', () {
      final comp = Composition.of(positions, [
        appt('1', 'chair', 'a'),
        appt('2', 'member', 'b'),
      ], now);
      expect(comp.seats, 5);
      expect(comp.filledSeats, 2);
      expect(comp.vacantSeats, 3);
      expect(comp.members, 2);
      expect(comp.vacancies.map((l) => l.position.id), ['sec', 'member']);
      expect(comp.lines.map((l) => l.position.id), ['chair', 'sec', 'member']);
    });

    test('an expired term does not fill a seat; a former holder does not', () {
      final comp = Composition.of(positions, [
        appt('1', 'chair', 'a', end: DateTime(2026, 6, 1)),
        appt('2', 'sec', 'b', status: 'resigned'),
      ], now);
      expect(comp.filledSeats, 0);
      expect(comp.vacantSeats, 5);
    });

    test('terms ending soon are counted', () {
      final comp = Composition.of(positions, [
        appt('1', 'chair', 'a', end: DateTime(2027, 1, 10)),
        appt('2', 'sec', 'b', end: DateTime(2028, 1, 10)),
      ], now);
      expect(comp.expiring, 1);
    });

    test('a position with no seat limit is never vacant', () {
      final comp = Composition.of([pos('m', 'Member', seats: null)], [], now);
      expect(comp.vacancies, isEmpty);
      expect(comp.seats, 0);
    });
  });

  group('appointment rules', () {
    final chair = pos('chair', 'Chairperson');
    final current = [appt('1', 'chair', 'a')];

    String? problem({
      String? member = 'b',
      String? position = 'chair',
      DateTime? appointed,
      DateTime? start,
      DateTime? end,
    }) => appointmentProblem(
      memberId: member,
      positionId: position,
      appointedOn: appointed ?? DateTime(2026, 12, 1),
      termStart: start ?? DateTime(2026, 12, 1),
      termEnd: end,
      current: current,
      position: chair,
    );

    test('needs a member, a position and dates', () {
      expect(problem(member: null), 'gvPickMember');
      expect(problem(position: null), 'gvPickPosition');
      expect(
        appointmentProblem(
          memberId: 'b',
          positionId: 'chair',
          appointedOn: null,
          termStart: DateTime(2026),
        ),
        'gvDatesRequired',
      );
    });

    test('the end cannot be before the start', () {
      expect(problem(end: DateTime(2026, 11, 1)), 'gvTermEndBefore');
      expect(problem(end: DateTime(2026, 12, 1)), isNot('gvTermEndBefore'));
    });

    test('the same person cannot hold the same seat twice', () {
      expect(problem(member: 'a'), 'gvAlreadyHolds');
    });

    test('a full position refuses another person', () {
      expect(problem(member: 'b'), 'gvSeatsFull');
    });

    test(
      'a position with free seats accepts, and a former holder does not block',
      () {
        final member = pos('member', 'Member', seats: 2);
        expect(
          appointmentProblem(
            memberId: 'c',
            positionId: 'member',
            appointedOn: DateTime(2026),
            termStart: DateTime(2026),
            current: [
              appt('1', 'member', 'a'),
              appt('2', 'member', 'b', status: 'removed'),
            ],
            position: member,
          ),
          isNull,
        );
      },
    );

    test('a seat in a committee does not count against the board seat', () {
      expect(
        appointmentProblem(
          memberId: 'a',
          positionId: 'chair',
          appointedOn: DateTime(2026),
          termStart: DateTime(2026),
          current: [
            appt('1', 'chair', 'a', body: 'committee', committee: 'fin'),
          ],
          position: chair,
          committeeId: 'music',
        ),
        isNull,
      );
    });
  });

  test(
    'a person can hold seats in several bodies without any one creating another',
    () {
      final seats = [
        appt('1', 'chair', 'a'),
        appt('2', 'chair', 'a', body: 'office'),
        appt('3', 'member', 'a', body: 'committee', committee: 'fin'),
      ];
      expect(seats.map((s) => s.body).toSet(), {
        'board',
        'office',
        'committee',
      });
      expect(seats.every((s) => s.memberId == 'a'), isTrue);
    },
  );

  test('contact details appear only when the database sent them', () {
    expect(appt('1', 'c', 'a').phone, isNull);
    expect(appt('1', 'c', 'a', phone: '0700').phone, '0700');
  });

  group('resolution statuses', () {
    test('read the database words; the old implemented counts as done', () {
      expect(
        ResolutionStatus.fromValue('under_review'),
        ResolutionStatus.underReview,
      );
      expect(
        ResolutionStatus.fromValue('in_progress'),
        ResolutionStatus.inProgress,
      );
      expect(ResolutionStatus.implemented.isDone, isTrue);
      expect(ResolutionStatus.completed.isDone, isTrue);
      expect(ResolutionStatus.proposed.isPending, isTrue);
      expect(ResolutionStatus.underReview.isPending, isTrue);
      expect(ResolutionStatus.approved.isPending, isFalse);
    });

    test('an approved or running decision is overdue past its deadline', () {
      BoardResolution r(ResolutionStatus s) => BoardResolution(
        id: 'r',
        choirId: 'c',
        title: 't',
        status: s,
        deadline: DateTime(2026, 11, 1),
      );
      expect(r(ResolutionStatus.inProgress).isOverdue(now), isTrue);
      expect(r(ResolutionStatus.approved).isOverdue(now), isTrue);
      expect(r(ResolutionStatus.completed).isOverdue(now), isFalse);
      expect(r(ResolutionStatus.rejected).isOverdue(now), isFalse);
    });
  });

  group('meeting attendance', () {
    MeetingMark mark(String member, String status, [String meeting = 'm1']) =>
        MeetingMark(meetingId: meeting, memberId: member, status: status);

    test(
      'uses the same rate as the Attendance screen; invited is not counted',
      () {
        final c = meetingCounts([
          mark('a', 'present'),
          mark('b', 'late'),
          mark('c', 'absent'),
          mark('d', 'excused'),
          mark('e', 'invited'),
        ]);
        expect(c.total, 4);
        expect(c.rate, 50);
      },
    );

    test('nobody marked gives no rate, not zero', () {
      expect(meetingCounts([mark('a', 'invited')]).rate, isNull);
    });

    test('per member across meetings', () {
      final per = attendanceByMember([
        mark('a', 'present', 'm1'),
        mark('a', 'absent', 'm2'),
        mark('b', 'present', 'm1'),
      ]);
      expect(per['a']!.rate, 50);
      expect(per['b']!.rate, 100);
    });
  });

  group('reports', () {
    final r = GovReports((k) => k, (d) => 'D', now, false);
    final rows = [
      appt('1', 'chair', 'a', phone: '0700'),
      appt('2', 'sec', 'b'),
    ];

    List<String> flat(List<ReportSection> sections) => [
      for (final s in sections) ...[...s.headers, ...s.rows.expand((x) => x)],
    ];

    test('the board report has no phone column without contact permission', () {
      final without = flat(
        r.current(choir: 'C', by: 'Me', title: 'T', rows: rows),
      );
      expect(without, isNot(contains('phone')));
      expect(without, isNot(contains('0700')));
      final withContact = flat(
        r.current(choir: 'C', by: 'Me', title: 'T', rows: rows, contact: true),
      );
      expect(withContact, contains('phone'));
      expect(withContact, contains('0700'));
    });

    test(
      'the composition report carries filled, vacant and expiring numbers',
      () {
        final comp = Composition.of(
          [pos('chair', 'Chair'), pos('sec', 'Sec')],
          [appt('1', 'chair', 'a')],
          now,
        );
        final text = flat(
          r.composition(choir: 'C', by: 'Me', title: 'T', comp: comp),
        );
        expect(
          text,
          containsAll(['gvSeats', 'gvFilled', 'gvVacant', 'Chair', 'Sec']),
        );
        expect(text.where((s) => s == '2').isNotEmpty, isTrue);
      },
    );

    test('the tenure report keeps ended appointments with their reasons', () {
      final ended = GovAppointment.fromJson({
        'id': '9',
        'body': 'board',
        'position_id': 'chair',
        'position_name': 'Chair',
        'member_id': 'z',
        'full_name': 'Former',
        'appointed_on': '2020-01-01',
        'term_start': '2020-01-01',
        'term_end': '2023-01-01',
        'status': 'resigned',
        'ended_on': '2022-05-05',
        'end_reason': 'Moved away',
      });
      final text = flat(r.tenure(choir: 'C', by: 'Me', rows: [ended]));
      expect(text, contains('Former'));
      expect(text, contains('Moved away'));
      expect(text, contains('gvPhase_resigned'));
    });

    test(
      'the board attendance report lists each member with the shared rate',
      () {
        final text = flat(
          r.boardAttendance(
            choir: 'C',
            by: 'Me',
            names: {'a': 'Ann'},
            marks: [
              const MeetingMark(
                meetingId: '1',
                memberId: 'a',
                status: 'present',
              ),
              const MeetingMark(
                meetingId: '2',
                memberId: 'a',
                status: 'absent',
              ),
            ],
          ),
        );
        expect(text, contains('Ann'));
        expect(text, contains('50.0%'));
      },
    );
  });
}
