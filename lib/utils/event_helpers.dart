import '../models/models.dart';

/// Counts for one event's responses.
class RegistrationSummary {
  const RegistrationSummary({
    required this.going,
    required this.waitlisted,
    required this.notGoing,
    required this.maybe,
    this.capacity,
  });

  /// Going places that count toward the limit (the waiting list is apart).
  factory RegistrationSummary.from(List<EventRsvp> rsvps, {int? capacity}) {
    var going = 0, waitlisted = 0, notGoing = 0, maybe = 0;
    for (final r in rsvps) {
      switch (r.response) {
        case RsvpResponse.going:
          r.waitlisted ? waitlisted++ : going++;
        case RsvpResponse.notGoing:
          notGoing++;
        case RsvpResponse.maybe:
          maybe++;
      }
    }
    return RegistrationSummary(
      going: going,
      waitlisted: waitlisted,
      notGoing: notGoing,
      maybe: maybe,
      capacity: capacity,
    );
  }

  final int going;
  final int waitlisted;
  final int notGoing;
  final int maybe;
  final int? capacity;

  /// Places still free, or null when there is no limit.
  int? get spacesLeft =>
      capacity == null ? null : (capacity! - going).clamp(0, capacity!);

  bool get isFull => capacity != null && going >= capacity!;
}

enum RegistrationState { notRequired, open, closed, cancelled }

/// Whether people can still respond to [event] at [now].
RegistrationState registrationState(EventModel event, DateTime now) {
  if (event.isCancelled) return RegistrationState.cancelled;
  if (!event.registrationRequired) return RegistrationState.notRequired;
  final deadline = event.registrationDeadline;
  if (deadline != null && now.isAfter(deadline)) {
    return RegistrationState.closed;
  }
  return RegistrationState.open;
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The Monday of the week that holds [day].
DateTime startOfWeek(DateTime day) =>
    dateOnly(day).subtract(Duration(days: day.weekday - DateTime.monday));

/// Six weeks of days, Monday first, covering the month of [month].
List<DateTime> monthGrid(DateTime month) {
  final first = DateTime(month.year, month.month);
  final start = startOfWeek(first);
  return [
    for (var i = 0; i < 42; i++)
      DateTime(start.year, start.month, start.day + i),
  ];
}

List<EventModel> eventsOnDay(List<EventModel> events, DateTime day) =>
    events.where((e) => isSameDay(e.startsAt, day)).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

/// Events grouped by day, in date order.
Map<DateTime, List<EventModel>> groupByDay(List<EventModel> events) {
  final sorted = [...events]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  final grouped = <DateTime, List<EventModel>>{};
  for (final e in sorted) {
    grouped.putIfAbsent(dateOnly(e.startsAt), () => []).add(e);
  }
  return grouped;
}

/// Weekly repeats of [first], [count] in all (the first included).
List<DateTime> weeklyOccurrences(DateTime first, int count) => [
  for (var i = 0; i < count; i++)
    DateTime(
      first.year,
      first.month,
      first.day + 7 * i,
      first.hour,
      first.minute,
    ),
];

/// "Going" is not attendance: someone who said they would come and did not is
/// absent. Returns the people who said going and were not marked present or
/// late.
Set<String> noShows({
  required Iterable<String> goingUserIds,
  required Map<String, String> attendanceByUser,
}) => {
  for (final id in goingUserIds)
    if (attendanceByUser[id] != 'present' && attendanceByUser[id] != 'late') id,
};
