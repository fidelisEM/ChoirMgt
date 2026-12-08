import 'treasurer_report_sheet.dart';

/// Counts of marks, and the one attendance rate used on this screen:
/// (present + late) / (present + late + absent + excused).
///
/// Excused is not "attended" but it is not an ordinary absence either, so it
/// has its own count and stays in the total. A member with no mark for a
/// session is simply not counted. With nothing recorded there is no rate: it
/// is null, never 0 or 100.
class AttendanceCounts {
  const AttendanceCounts({
    this.present = 0,
    this.late = 0,
    this.absent = 0,
    this.excused = 0,
  });

  factory AttendanceCounts.fromJson(Map<String, dynamic> j) {
    int n(Object? v) => v is num ? v.toInt() : 0;
    return AttendanceCounts(
      present: n(j['present']),
      late: n(j['late']),
      absent: n(j['absent']),
      excused: n(j['excused']),
    );
  }

  final int present;
  final int late;
  final int absent;
  final int excused;

  int get total => present + late + absent + excused;
  int get attended => present + late;
  double? get rate => total == 0 ? null : attended / total * 100;

  AttendanceCounts operator +(AttendanceCounts o) => AttendanceCounts(
    present: present + o.present,
    late: late + o.late,
    absent: absent + o.absent,
    excused: excused + o.excused,
  );
}

/// Choices for the reporting period.
enum AttendancePeriod { today, week, month, lastMonth, year, custom }

class DateSpan {
  const DateSpan(this.from, this.to);
  final DateTime from;
  final DateTime to;
}

/// The first and last day of [period] as seen on [today]. Weeks start on
/// Monday. [custom] needs the dates it was given.
DateSpan periodSpan(
  AttendancePeriod period,
  DateTime today, {
  DateTime? customFrom,
  DateTime? customTo,
}) {
  final d = DateTime(today.year, today.month, today.day);
  switch (period) {
    case AttendancePeriod.today:
      return DateSpan(d, d);
    case AttendancePeriod.week:
      final monday = d.subtract(Duration(days: d.weekday - 1));
      return DateSpan(monday, monday.add(const Duration(days: 6)));
    case AttendancePeriod.month:
      return DateSpan(
        DateTime(d.year, d.month),
        DateTime(d.year, d.month + 1, 0),
      );
    case AttendancePeriod.lastMonth:
      return DateSpan(
        DateTime(d.year, d.month - 1),
        DateTime(d.year, d.month, 0),
      );
    case AttendancePeriod.year:
      return DateSpan(DateTime(d.year), DateTime(d.year, 12, 31));
    case AttendancePeriod.custom:
      final a = customFrom ?? d;
      final b = customTo ?? a;
      return b.isBefore(a) ? DateSpan(b, a) : DateSpan(a, b);
  }
}

/// What the cards show: the choir's active members and the marks in a period.
class AttendanceSummary {
  const AttendanceSummary({
    required this.members,
    required this.sessions,
    required this.counts,
  });

  factory AttendanceSummary.fromJson(Map<String, dynamic> j) =>
      AttendanceSummary(
        members: (j['members'] as num?)?.toInt() ?? 0,
        sessions: (j['sessions'] as num?)?.toInt() ?? 0,
        counts: AttendanceCounts.fromJson(j),
      );

  final int members;
  final int sessions;
  final AttendanceCounts counts;
}

/// One attendance session in the history.
class SessionRow {
  const SessionRow({
    required this.id,
    required this.title,
    required this.type,
    required this.date,
    required this.counts,
    this.recordedBy,
  });

  factory SessionRow.fromJson(Map<String, dynamic> j) => SessionRow(
    id: '${j['id']}',
    title: '${j['title'] ?? ''}',
    type: '${j['event_type'] ?? 'other'}',
    date: DateTime.tryParse('${j['date']}') ?? DateTime.now(),
    counts: AttendanceCounts.fromJson(j),
    recordedBy: j['recorded_by'] as String?,
  );

  final String id;
  final String title;
  final String type;
  final DateTime date;
  final AttendanceCounts counts;
  final String? recordedBy;
}

class SessionPage {
  const SessionPage({required this.rows, required this.total});
  final List<SessionRow> rows;
  final int total;
  int pages(int size) => total == 0 ? 1 : (total + size - 1) ~/ size;
}

class WeekPoint {
  const WeekPoint(this.week, this.counts);
  final DateTime week;
  final AttendanceCounts counts;
}

class TypePoint {
  const TypePoint(this.type, this.sessions, this.counts);
  final String type;
  final int sessions;
  final AttendanceCounts counts;
}

class MemberPerformance {
  const MemberPerformance({
    required this.id,
    required this.name,
    required this.memberId,
    required this.counts,
    this.voice,
  });

  factory MemberPerformance.fromJson(Map<String, dynamic> j) =>
      MemberPerformance(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        memberId: '${j['member_id'] ?? ''}',
        voice: j['voice'] as String?,
        counts: AttendanceCounts.fromJson(j),
      );

  final String id;
  final String name;
  final String memberId;
  final String? voice;
  final AttendanceCounts counts;
}

/// Trends, activity types and members for a period.
class AttendanceAnalytics {
  const AttendanceAnalytics({
    required this.weeks,
    required this.types,
    required this.members,
  });

  factory AttendanceAnalytics.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(Object? v) => [
      for (final e in (v as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    return AttendanceAnalytics(
      weeks: [
        for (final w in list(j['weekly']))
          WeekPoint(
            DateTime.tryParse('${w['week']}') ?? DateTime.now(),
            AttendanceCounts.fromJson(w),
          ),
      ],
      types: [
        for (final t in list(j['by_type']))
          TypePoint(
            '${t['event_type']}',
            (t['sessions'] as num?)?.toInt() ?? 0,
            AttendanceCounts.fromJson(t),
          ),
      ],
      members: [
        for (final m in list(j['members'])) MemberPerformance.fromJson(m),
      ],
    );
  }

  final List<WeekPoint> weeks;
  final List<TypePoint> types;
  final List<MemberPerformance> members;
}

/// A member needs at least this many marks in the period before they are
/// ranked by rate: one absence out of one mark is not "0% attendance".
const minMarksToRank = 3;

/// A member with this many absences (or late marks) in the period is listed
/// as repeating.
const repeatThreshold = 3;

class MemberLists {
  const MemberLists({
    required this.highest,
    required this.lowest,
    required this.repeatedAbsences,
    required this.frequentLate,
    required this.excused,
    required this.tooFewMarks,
  });

  final List<MemberPerformance> highest;
  final List<MemberPerformance> lowest;
  final List<MemberPerformance> repeatedAbsences;
  final List<MemberPerformance> frequentLate;
  final List<MemberPerformance> excused;

  /// Members left out of the two rankings for having too few marks.
  final int tooFewMarks;
}

/// Splits members into the lists the report shows. Rankings only include
/// members with at least [minMarksToRank] marks, best and worst first, ties
/// broken by more marks and then name so the order is stable.
MemberLists memberLists(List<MemberPerformance> members, {int top = 5}) {
  final ranked = [
    for (final m in members)
      if (m.counts.total >= minMarksToRank) m,
  ];
  int byRate(MemberPerformance a, MemberPerformance b) {
    final c = (b.counts.rate ?? 0).compareTo(a.counts.rate ?? 0);
    if (c != 0) return c;
    final t = b.counts.total.compareTo(a.counts.total);
    return t != 0 ? t : a.name.compareTo(b.name);
  }

  final best = [...ranked]..sort(byRate);
  final worst = [...ranked]..sort((a, b) => byRate(b, a));
  List<MemberPerformance> sorted(
    bool Function(MemberPerformance) test,
    int Function(MemberPerformance) key,
  ) =>
      ([
        for (final m in members)
          if (test(m)) m,
      ]..sort((a, b) {
        final c = key(b).compareTo(key(a));
        return c != 0 ? c : a.name.compareTo(b.name);
      }));
  return MemberLists(
    highest: best.take(top).toList(),
    lowest: worst.take(top).toList(),
    repeatedAbsences: sorted(
      (m) => m.counts.absent >= repeatThreshold,
      (m) => m.counts.absent,
    ),
    frequentLate: sorted(
      (m) => m.counts.late >= repeatThreshold,
      (m) => m.counts.late,
    ),
    excused: sorted((m) => m.counts.excused > 0, (m) => m.counts.excused),
    tooFewMarks: members.length - ranked.length,
  );
}

String _pct(AttendanceCounts c) =>
    c.rate == null ? '—' : '${c.rate!.toStringAsFixed(1)}%';

/// The tables for an export of the period: the choir, period and figures
/// first, then the sessions, then each member. The rate is the same one the
/// screen shows.
List<ReportSection> attendanceExportSections({
  required String choirName,
  required String periodLabel,
  required AttendanceSummary summary,
  required List<SessionRow> sessions,
  required List<MemberPerformance> members,
  required String Function(String key) t,
  required String Function(DateTime) date,
  required String exportedBy,
  required DateTime exportedAt,
}) {
  final c = summary.counts;
  return [
    ReportSection(
      title: t('atExportDetails'),
      headers: [t('mdExportItem'), t('mdExportValue')],
      rows: [
        [t('mdExportChoir'), choirName],
        [t('atPeriod'), periodLabel],
        [t('atSessions'), '${summary.sessions}'],
        [t('atPresent'), '${c.present}'],
        [t('atLate'), '${c.late}'],
        [t('atAbsent'), '${c.absent}'],
        [t('atExcused'), '${c.excused}'],
        [t('atRate'), _pct(c)],
        [t('mdExportedBy'), exportedBy],
        [t('mdExportedAt'), date(exportedAt)],
      ],
    ),
    ReportSection(
      title: t('atSessions'),
      headers: [
        t('atActivity'),
        t('atType'),
        t('atDate'),
        t('atPresent'),
        t('atLate'),
        t('atAbsent'),
        t('atExcused'),
        t('atRate'),
        t('atRecordedBy'),
      ],
      rows: [
        for (final s in sessions)
          [
            s.title,
            t('atType_${s.type}'),
            date(s.date),
            '${s.counts.present}',
            '${s.counts.late}',
            '${s.counts.absent}',
            '${s.counts.excused}',
            _pct(s.counts),
            s.recordedBy ?? '',
          ],
      ],
    ),
    ReportSection(
      title: t('members'),
      headers: [
        t('mdMember'),
        t('mdMemberId'),
        t('mdVoice'),
        t('atPresent'),
        t('atLate'),
        t('atAbsent'),
        t('atExcused'),
        t('atRate'),
      ],
      rows: [
        for (final m in members)
          [
            m.name,
            m.memberId,
            m.voice == null ? '' : t('mdVoice_${m.voice}'),
            '${m.counts.present}',
            '${m.counts.late}',
            '${m.counts.absent}',
            '${m.counts.excused}',
            _pct(m.counts),
          ],
      ],
    ),
  ];
}
