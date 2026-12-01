import 'treasurer_report_sheet.dart';

/// An attendance report's figures as tables, for the on-screen tables and
/// for export.
List<ReportSection> attendanceReportSections({
  required int totalSessions,
  required double avgAttendanceRate,
  required Map<String, int> eventTypeBreakdown,
  required List<Map<String, String>> sessions,
  required List<Map<String, String>> members,
  required String Function(String) t,
}) {
  return [
    ReportSection(
      title: t('frSummary'),
      headers: [t('cbItem'), t('amount')],
      rows: [
        [t('attRptSessions'), '$totalSessions'],
        [t('reportAttendanceRateLabel'), '${avgAttendanceRate.round()}%'],
      ],
    ),
    if (eventTypeBreakdown.isNotEmpty)
      ReportSection(
        title: t('attRptEventType'),
        headers: [t('frType'), t('attRptSessions')],
        rows: [
          for (final e in eventTypeBreakdown.entries)
            [t('attType_${e.key}'), '${e.value}'],
        ],
      ),
    if (sessions.isNotEmpty)
      ReportSection(
        title: t('attRptSessions'),
        headers: [t('date'), t('frType'), t('reportAttendanceRateLabel')],
        rows: [
          for (final s in sessions)
            [s['date'] ?? '', s['type'] ?? '', s['rate'] ?? ''],
        ],
      ),
    if (members.isNotEmpty)
      ReportSection(
        title: t('members'),
        headers: [
          t('ysMember'),
          t('memberIdLabel'),
          t('attRptPresent'),
          t('attRptLate'),
          t('attRptAbsent'),
          t('attExcused'),
          t('reportAttendanceRateLabel'),
        ],
        rows: [
          for (final m in members)
            [
              m['name'] ?? '',
              m['registration'] ?? '',
              m['present'] ?? '0',
              m['late'] ?? '0',
              m['absent'] ?? '0',
              m['excused'] ?? '0',
              m['rate'] ?? '0%',
            ],
        ],
      ),
  ];
}
