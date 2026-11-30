import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/event_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

EventRsvp rsvp(String user, RsvpResponse r, {bool waitlisted = false}) =>
    EventRsvp(
      id: user,
      eventId: 'e',
      userId: user,
      response: r,
      respondedAt: DateTime(2026),
      waitlisted: waitlisted,
    );

EventModel event({
  bool registration = true,
  DateTime? deadline,
  int? capacity,
  EventStatus status = EventStatus.published,
  DateTime? starts,
}) => EventModel(
  id: 'e',
  choirId: 'c',
  title: 'Retreat',
  startsAt: starts ?? DateTime(2026, 12, 20, 9),
  registrationRequired: registration,
  registrationDeadline: deadline,
  capacity: capacity,
  status: status,
);

void main() {
  group('RegistrationSummary', () {
    test('counts each answer and keeps the waiting list apart', () {
      final summary = RegistrationSummary.from([
        rsvp('a', RsvpResponse.going),
        rsvp('b', RsvpResponse.going),
        rsvp('c', RsvpResponse.going, waitlisted: true),
        rsvp('d', RsvpResponse.notGoing),
        rsvp('e', RsvpResponse.maybe),
      ], capacity: 2);
      expect(summary.going, 2);
      expect(summary.waitlisted, 1);
      expect(summary.notGoing, 1);
      expect(summary.maybe, 1);
      expect(summary.spacesLeft, 0);
      expect(summary.isFull, isTrue);
    });

    test('maybe does not use a place', () {
      final summary = RegistrationSummary.from([
        rsvp('a', RsvpResponse.maybe),
        rsvp('b', RsvpResponse.maybe),
      ], capacity: 2);
      expect(summary.going, 0);
      expect(summary.spacesLeft, 2);
      expect(summary.isFull, isFalse);
    });

    test('with no limit there is no count of spaces and it is never full', () {
      final summary = RegistrationSummary.from([
        for (var i = 0; i < 50; i++) rsvp('u$i', RsvpResponse.going),
      ]);
      expect(summary.spacesLeft, isNull);
      expect(summary.isFull, isFalse);
    });
  });

  group('registrationState', () {
    final now = DateTime(2026, 12, 10);

    test('is not required when the event has no registration', () {
      expect(
        registrationState(event(registration: false), now),
        RegistrationState.notRequired,
      );
    });

    test('is open before the deadline and closed after it', () {
      final deadline = DateTime(2026, 12, 15);
      expect(
        registrationState(event(deadline: deadline), now),
        RegistrationState.open,
      );
      expect(
        registrationState(event(deadline: deadline), DateTime(2026, 12, 16)),
        RegistrationState.closed,
      );
    });

    test('is open with no deadline', () {
      expect(registrationState(event(), now), RegistrationState.open);
    });

    test('a cancelled event takes no responses', () {
      expect(
        registrationState(event(status: EventStatus.cancelled), now),
        RegistrationState.cancelled,
      );
    });
  });

  group('calendar helpers', () {
    test('the month grid is six Monday-first weeks', () {
      final grid = monthGrid(DateTime(2026, 11));
      expect(grid.length, 42);
      expect(grid.first.weekday, DateTime.monday);
      expect(grid.first, DateTime(2026, 10, 26));
      expect(grid.contains(DateTime(2026, 11, 30)), isTrue);
    });

    test('the week starts on Monday', () {
      expect(startOfWeek(DateTime(2026, 11, 18)), DateTime(2026, 11, 16));
      expect(startOfWeek(DateTime(2026, 11, 22)), DateTime(2026, 11, 16));
    });

    test('groups events by day in date order', () {
      final grouped = groupByDay([
        event(starts: DateTime(2026, 11, 20, 18)),
        event(starts: DateTime(2026, 11, 19, 10)),
        event(starts: DateTime(2026, 11, 20, 8)),
      ]);
      expect(grouped.keys.toList(), [
        DateTime(2026, 11, 19),
        DateTime(2026, 11, 20),
      ]);
      expect(grouped[DateTime(2026, 11, 20)]!.first.startsAt.hour, 8);
    });

    test('weekly repeats keep the time', () {
      final repeats = weeklyOccurrences(DateTime(2026, 11, 18, 17, 30), 3);
      expect(repeats, [
        DateTime(2026, 11, 18, 17, 30),
        DateTime(2026, 11, 25, 17, 30),
        DateTime(2026, 12, 2, 17, 30),
      ]);
    });
  });

  group('noShows', () {
    test('going but not present or late is a no-show', () {
      expect(
        noShows(
          goingUserIds: ['a', 'b', 'c', 'd'],
          attendanceByUser: {'a': 'present', 'b': 'late', 'c': 'absent'},
        ),
        {'c', 'd'},
      );
    });
  });

  group('EventModel', () {
    test('reads a row with its category', () {
      final e = EventModel.fromJson({
        'id': 'e1',
        'choir_id': 'c1',
        'title': 'Rehearsal',
        'starts_at': '2026-11-20T15:00:00Z',
        'status': 'published',
        'registration_required': true,
        'capacity': 40,
        'links': [
          {'title': 'Programme', 'url': 'https://x.test/p.pdf'},
        ],
        'event_categories': {
          'id': 'k1',
          'key': 'rehearsal',
          'name': 'Rehearsal',
        },
      });
      expect(e.category!.isRehearsal, isTrue);
      expect(e.hasLimit, isTrue);
      expect(e.links.single.title, 'Programme');
    });

    test('is past once it ended', () {
      final e = event(starts: DateTime(2026, 11, 1));
      expect(e.isPast(DateTime(2026, 11, 2)), isTrue);
      expect(e.isPast(DateTime(2026, 10, 31)), isFalse);
    });
  });
}
