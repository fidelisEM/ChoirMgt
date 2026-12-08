import '../models/models.dart';

/// One line of a single member's attendance sheet.
class MemberAttendanceLine {
  const MemberAttendanceLine({
    required this.date,
    required this.event,
    required this.status,
    this.reason,
  });

  final DateTime date;
  final String event;
  final AttendanceStatus status;
  final String? reason;
}

/// This member's attendance, and only theirs, between [from] and [to]
/// (inclusive, whole days), oldest first. [sessionTitles] names the events by
/// session id. Records of any other member are never included.
List<MemberAttendanceLine> memberAttendanceLines({
  required String memberId,
  required Iterable<AttendanceModel> records,
  required Map<String, String> sessionTitles,
  required DateTime from,
  required DateTime to,
  String fallbackEvent = '',
}) {
  final start = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day, 23, 59, 59, 999);
  final lines = [
    for (final r in records)
      if (r.memberId == memberId &&
          !r.eventDate.isBefore(start) &&
          !r.eventDate.isAfter(end))
        MemberAttendanceLine(
          date: r.eventDate,
          event: sessionTitles[r.sessionId] ?? fallbackEvent,
          status: r.status,
          reason: r.absenceReason,
        ),
  ]..sort((a, b) => a.date.compareTo(b.date));
  return lines;
}

/// The table for the export: the member's identification at the top, then
/// event, date and attendance status for each record. [statusLabel] gives the
/// words for a status in the person's language.
List<List<String>> memberAttendanceSheet({
  required String memberName,
  required String registrationNumber,
  required String choirName,
  required List<MemberAttendanceLine> lines,
  required String Function(AttendanceStatus) statusLabel,
  required List<String> headers,
  required String nameLabel,
  required String idLabel,
  required String choirLabel,
  String Function(String reason)? reasonLabel,
}) {
  String status(MemberAttendanceLine l) {
    final reason = l.reason;
    if (reason == null) return statusLabel(l.status);
    return '${statusLabel(l.status)}: ${reasonLabel?.call(reason) ?? reason}';
  }

  String day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  return [
    [nameLabel, memberName],
    [idLabel, registrationNumber],
    [choirLabel, choirName],
    [],
    headers,
    for (final l in lines) [l.event, day(l.date), status(l)],
  ];
}
