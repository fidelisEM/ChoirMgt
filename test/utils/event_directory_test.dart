import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/event_directory.dart';
import 'package:flutter_test/flutter_test.dart';

EventModel event({
  required DateTime starts,
  DateTime? ends,
  EventStatus status = EventStatus.published,
  String? phase,
  bool registration = false,
  int? capacity,
  int? going,
  DateTime? deadline,
  Map<String, dynamic>? attendance,
  String organizer = '',
  String? creator,
}) => EventModel(
  id: 'e',
  choirId: 'c',
  title: 'Rehearsal',
  startsAt: starts,
  endsAt: ends,
  status: status,
  phase: phase,
  registrationRequired: registration,
  capacity: capacity,
  going: going,
  registrationDeadline: deadline,
  attendance: attendance,
  organizer: organizer,
  creatorName: creator,
);

void main() {
  final now = DateTime(2026, 12, 3, 12);

  group('phase', () {
    test('future is upcoming', () {
      expect(phaseOf(event(starts: DateTime(2026, 12, 4)), now), 'upcoming');
    });
    test('started with an end still to come is ongoing', () {
      expect(
        phaseOf(
          event(
            starts: DateTime(2026, 12, 3, 10),
            ends: DateTime(2026, 12, 3, 14),
          ),
          now,
        ),
        'ongoing',
      );
    });
    test(
      'started with no end time is completed (the app\'s existing rule)',
      () {
        expect(
          phaseOf(event(starts: DateTime(2026, 12, 3, 10)), now),
          'completed',
        );
      },
    );
    test('past is completed', () {
      expect(
        phaseOf(
          event(starts: DateTime(2026, 11, 1), ends: DateTime(2026, 11, 1, 2)),
          now,
        ),
        'completed',
      );
    });
    test('cancelled and draft win over time', () {
      expect(
        phaseOf(
          event(starts: DateTime(2026, 12, 4), status: EventStatus.cancelled),
          now,
        ),
        'cancelled',
      );
      expect(
        phaseOf(
          event(starts: DateTime(2026, 11, 1), status: EventStatus.draft),
          now,
        ),
        'draft',
      );
    });
    test('the database\'s answer is used when it gave one', () {
      expect(
        phaseOf(event(starts: DateTime(2020), phase: 'upcoming'), now),
        'upcoming',
      );
    });
  });

  group('dates', () {
    final starts = DateTime(2026, 12, 10, 18);
    test('end must be after start', () {
      expect(
        eventDateProblem(starts: starts, ends: starts, registration: false),
        'evEndBeforeStart',
      );
      expect(
        eventDateProblem(
          starts: starts,
          ends: starts.add(const Duration(hours: 1)),
          registration: false,
        ),
        isNull,
      );
    });
    test('the deadline must not be after the start, when registering', () {
      expect(
        eventDateProblem(
          starts: starts,
          deadline: starts.add(const Duration(hours: 1)),
          registration: true,
        ),
        'evDeadlineAfterStart',
      );
      expect(
        eventDateProblem(
          starts: starts,
          deadline: starts.add(const Duration(hours: 1)),
          registration: false,
        ),
        isNull,
      );
    });
    test('optional parts may be empty', () {
      expect(eventDateProblem(starts: starts, registration: true), isNull);
    });
  });

  group('registration label', () {
    final soon = DateTime(2026, 12, 20);
    test('not required has no label', () {
      expect(registrationLabelKey(event(starts: soon), now), isNull);
    });
    test('open, full, closed and cancelled', () {
      expect(
        registrationLabelKey(
          event(starts: soon, registration: true, capacity: 5, going: 2),
          now,
        ),
        'evRegOpen',
      );
      expect(
        registrationLabelKey(
          event(starts: soon, registration: true, capacity: 5, going: 5),
          now,
        ),
        'evRegFull',
      );
      expect(
        registrationLabelKey(
          event(
            starts: soon,
            registration: true,
            deadline: DateTime(2026, 12, 1),
          ),
          now,
        ),
        'evRegClosed',
      );
      expect(
        registrationLabelKey(
          event(
            starts: soon,
            registration: true,
            status: EventStatus.cancelled,
          ),
          now,
        ),
        'evRegCancelled',
      );
    });
  });

  test('the organiser falls back to who created the event', () {
    expect(
      event(
        starts: now,
        organizer: 'Parish office',
        creator: 'Ann',
      ).organizerName,
      'Parish office',
    );
    expect(event(starts: now, creator: 'Ann').organizerName, 'Ann');
    expect(event(starts: now).organizerName, '');
  });

  test('event attendance uses the one shared rate; none recorded is null', () {
    final e = event(
      starts: now,
      attendance: {'present': 6, 'late': 2, 'absent': 1, 'excused': 1},
    );
    expect(eventAttendance(e)!.rate, 80);
    expect(eventAttendance(event(starts: now)), isNull);
    expect(
      eventAttendance(
        event(
          starts: now,
          attendance: {'present': 0, 'late': 0, 'absent': 0, 'excused': 0},
        ),
      ),
      isNull,
    );
  });

  test('a query changes one thing and keeps the rest', () {
    const q = EventQuery(text: 'mass', phase: 'upcoming', page: 3);
    expect(q.copyWith(venue: 'Hall').phase, 'upcoming');
    expect(q.copyWith(phase: null).phase, isNull);
    expect(q.filtered, isTrue);
    expect(const EventQuery().filtered, isFalse);
  });

  group('export', () {
    List<List<String>> rows(bool withAttendance) => eventExportSections(
      events: [
        event(
          starts: DateTime(2026, 12, 4, 18),
          ends: DateTime(2026, 12, 4, 20),
          going: 4,
          attendance: {'present': 3, 'late': 1, 'absent': 0, 'excused': 0},
        ),
      ],
      choirName: 'Choir',
      query: const EventQuery(phase: 'upcoming', venue: 'Hall'),
      categoryName: null,
      withAttendance: withAttendance,
      t: (k) => k,
      date: (d) => 'D',
      time: (d) => 'T',
      exportedBy: 'Me',
      exportedAt: now,
    ).map((s) => [...s.headers, ...s.rows.expand((r) => r)]).toList();

    test('names the filters used', () {
      final text = rows(true).first.join('|');
      expect(text, contains('evPhase_upcoming'));
      expect(text, contains('Hall'));
    });
    test('holds attendance only for people allowed to see it', () {
      expect(rows(true).last, contains('atRate'));
      expect(rows(false).last, isNot(contains('atRate')));
      expect(rows(false).last, isNot(contains('atPresent')));
    });
    test('the rate matches the Attendance screen\'s', () {
      expect(rows(true).last, contains('100.0%'));
    });
  });
}
