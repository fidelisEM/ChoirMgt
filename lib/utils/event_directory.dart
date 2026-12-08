import '../models/models.dart';
import 'attendance_figures.dart';
import 'treasurer_report_sheet.dart';

/// Where an event stands, as the database works it out from its own clock.
/// An event with no end time is over as soon as it starts.
const eventPhases = ['upcoming', 'ongoing', 'completed', 'cancelled'];

enum EventSort { date, title, status }

extension EventSortValue on EventSort {
  String get value => name;
}

/// What to look for in a choir's events. All of it is sent to the database.
class EventQuery {
  const EventQuery({
    this.phase,
    this.categoryId,
    this.from,
    this.to,
    this.text = '',
    this.venue = '',
    this.organizer = '',
    this.sort = EventSort.date,
    this.descending = false,
    this.page = 0,
    this.pageSize = 20,
  });

  /// upcoming, ongoing, completed, cancelled or draft; null for all.
  final String? phase;
  final String? categoryId;

  /// Events starting at or after [from] and before [to].
  final DateTime? from;
  final DateTime? to;
  final String text;
  final String venue;
  final String organizer;
  final EventSort sort;
  final bool descending;
  final int page;
  final int pageSize;

  bool get filtered =>
      phase != null ||
      categoryId != null ||
      from != null ||
      to != null ||
      text.trim().isNotEmpty ||
      venue.trim().isNotEmpty ||
      organizer.trim().isNotEmpty;

  EventQuery copyWith({
    Object? phase = _keep,
    Object? categoryId = _keep,
    Object? from = _keep,
    Object? to = _keep,
    String? text,
    String? venue,
    String? organizer,
    EventSort? sort,
    bool? descending,
    int? page,
    int? pageSize,
  }) => EventQuery(
    phase: identical(phase, _keep) ? this.phase : phase as String?,
    categoryId: identical(categoryId, _keep)
        ? this.categoryId
        : categoryId as String?,
    from: identical(from, _keep) ? this.from : from as DateTime?,
    to: identical(to, _keep) ? this.to : to as DateTime?,
    text: text ?? this.text,
    venue: venue ?? this.venue,
    organizer: organizer ?? this.organizer,
    sort: sort ?? this.sort,
    descending: descending ?? this.descending,
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
  );

  static const _keep = Object();
}

/// The cards: counts for the whole choir. A null is a figure that could not
/// be read; it is never shown as zero.
class EventSummary {
  const EventSummary({
    this.total,
    this.upcoming,
    this.ongoing,
    this.completed,
    this.cancelled,
    this.draft,
  });

  factory EventSummary.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : null;
    return EventSummary(
      total: n(j['total']),
      upcoming: n(j['upcoming']),
      ongoing: n(j['ongoing']),
      completed: n(j['completed']),
      cancelled: n(j['cancelled']),
      draft: n(j['draft']),
    );
  }

  final int? total;
  final int? upcoming;
  final int? ongoing;
  final int? completed;
  final int? cancelled;
  final int? draft;
}

class EventPage {
  const EventPage({required this.rows, required this.total});

  factory EventPage.fromJson(Map<String, dynamic> j) => EventPage(
    rows: [
      for (final r in (j['rows'] as List? ?? const []))
        EventModel.fromJson(Map<String, dynamic>.from(r as Map)),
    ],
    total: (j['total'] as num?)?.toInt() ?? 0,
  );

  final List<EventModel> rows;
  final int total;
  int pages(int size) => total == 0 ? 1 : (total + size - 1) ~/ size;
}

/// One entry of an event's history.
class EventChange {
  const EventChange({
    required this.field,
    required this.at,
    this.oldValue,
    this.newValue,
    this.by,
  });

  final String field;
  final DateTime at;
  final String? oldValue;
  final String? newValue;
  final String? by;
}

/// The phase to show for [e]: the database's when it gave one, otherwise
/// worked out here with the same rule.
String phaseOf(EventModel e, DateTime now) {
  final given = e.phase;
  if (given != null) return given;
  if (e.isCancelled) return 'cancelled';
  if (e.isDraft) return 'draft';
  if (e.startsAt.isAfter(now)) return 'upcoming';
  final end = e.endsAt;
  if (end != null && !end.isBefore(now)) return 'ongoing';
  return 'completed';
}

/// Attendance of an event as the same counts and rate used on the Attendance
/// screen, or null when the person may not see them or none were recorded.
AttendanceCounts? eventAttendance(EventModel e) {
  final a = e.attendance;
  if (a == null) return null;
  final c = AttendanceCounts.fromJson(a);
  return c.total == 0 ? null : c;
}

/// Whether registration is open, full or closed for [e] at [now], as the
/// person sees it. Null when registration is not required.
String? registrationLabelKey(EventModel e, DateTime now) {
  if (e.isCancelled) return 'evRegCancelled';
  if (!e.registrationRequired) return null;
  final deadline = e.registrationDeadline;
  if (deadline != null && now.isAfter(deadline)) return 'evRegClosed';
  if (e.capacity != null && (e.going ?? 0) >= e.capacity!) return 'evRegFull';
  return 'evRegOpen';
}

/// Validates the dates of an event form. Returns the translation key of the
/// first problem, or null when they are fine.
String? eventDateProblem({
  required DateTime starts,
  DateTime? ends,
  DateTime? deadline,
  required bool registration,
}) {
  if (ends != null && !ends.isAfter(starts)) return 'evEndBeforeStart';
  if (registration && deadline != null && deadline.isAfter(starts)) {
    return 'evDeadlineAfterStart';
  }
  return null;
}

/// Tables for an export of [events]: the choir and the filters used, then one
/// row per event. Attendance is included only when [withAttendance] is true,
/// so an export holds nothing its maker could not see on screen.
List<ReportSection> eventExportSections({
  required List<EventModel> events,
  required String choirName,
  required EventQuery query,
  required String? categoryName,
  required bool withAttendance,
  required String Function(String key) t,
  required String Function(DateTime) date,
  required String Function(DateTime) time,
  required String exportedBy,
  required DateTime exportedAt,
}) {
  final now = exportedAt;
  final filters = <List<String>>[
    [t('mdExportChoir'), choirName],
    if (query.phase != null) [t('evStatus'), t('evPhase_${query.phase}')],
    if (categoryName != null) [t('evCategory'), categoryName],
    if (query.from != null) [t('evFrom'), date(query.from!)],
    if (query.to != null) [t('evTo'), date(query.to!)],
    if (query.venue.trim().isNotEmpty) [t('evVenue'), query.venue.trim()],
    if (query.organizer.trim().isNotEmpty)
      [t('evOrganizer'), query.organizer.trim()],
    if (query.text.trim().isNotEmpty) [t('mdSearch'), query.text.trim()],
    [t('evExportCount'), '${events.length}'],
    [t('mdExportedBy'), exportedBy],
    [t('mdExportedAt'), date(exportedAt)],
  ];
  return [
    ReportSection(
      title: t('atExportDetails'),
      headers: [t('mdExportItem'), t('mdExportValue')],
      rows: filters,
    ),
    ReportSection(
      title: t('evEvents'),
      headers: [
        t('evTitle'),
        t('evCategory'),
        t('atDate'),
        t('evTime'),
        t('evVenue'),
        t('evStatus'),
        t('evOrganizer'),
        t('evGoing'),
        if (withAttendance) t('atPresent'),
        if (withAttendance) t('atLate'),
        if (withAttendance) t('atAbsent'),
        if (withAttendance) t('atExcused'),
        if (withAttendance) t('atRate'),
      ],
      rows: [
        for (final e in events)
          [
            e.title,
            e.category?.name ?? '',
            date(e.startsAt),
            e.endsAt == null
                ? time(e.startsAt)
                : '${time(e.startsAt)} - ${time(e.endsAt!)}',
            e.venue,
            t('evPhase_${phaseOf(e, now)}'),
            e.organizerName,
            e.going?.toString() ?? '',
            if (withAttendance) ...[for (final v in _attendanceCells(e)) v],
          ],
      ],
    ),
  ];
}

List<String> _attendanceCells(EventModel e) {
  final c = eventAttendance(e);
  if (c == null) return ['', '', '', '', ''];
  return [
    '${c.present}',
    '${c.late}',
    '${c.absent}',
    '${c.excused}',
    c.rate == null ? '—' : '${c.rate!.toStringAsFixed(1)}%',
  ];
}
