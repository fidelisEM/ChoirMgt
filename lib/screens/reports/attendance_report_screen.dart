import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/report_service.dart';
import '../../services/sheet_export.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/attendance_report_sheet.dart';
import '../../utils/report_period.dart';
import '../../widgets/page_column.dart';
import '../../widgets/report_ui.dart';

/// How well the choir has been attending: how many sessions, the average
/// attendance rate, a breakdown by kind of session, and each member's own
/// present/late/absent record.
class AttendanceReportScreen extends StatefulWidget {
  const AttendanceReportScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<AttendanceReportScreen> createState() => _AttendanceReportScreenState();
}

class _AttendanceReportScreenState extends State<AttendanceReportScreen> {
  final _service = ReportService();
  ReportPeriod _period = ReportPeriod.thisYear;
  DateTimeRange? _custom;
  Map<String, dynamic> _report = {};
  String? _typeFilter;
  bool _loading = true;
  String? _error;

  ({DateTime from, DateTime to}) get _range {
    final c = _custom;
    if (_period == ReportPeriod.custom && c != null) {
      return (from: c.start, to: c.end);
    }
    return periodRange(_period, DateTime.now());
  }

  String get _periodText {
    final f = DateFormat('d MMM y');
    final r = _range;
    return '${f.format(r.from)} – ${f.format(r.to)}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final r = _range;
    final report = await _service.generateAttendanceReport(
      choirId: widget.choir.id,
      fromDate: r.from,
      toDate: r.to,
    );
    if (!mounted) return;
    if (report.isEmpty) {
      setState(() {
        _loading = false;
        _error = context.tr('reportCouldNotLoad');
      });
      return;
    }
    setState(() {
      _loading = false;
      _report = report;
      _typeFilter = null;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _custom,
    );
    if (picked == null) return;
    setState(() {
      _custom = picked;
      _period = ReportPeriod.custom;
    });
    await _load();
  }

  Map<String, dynamic> get _summary =>
      (_report['summary'] as Map<String, dynamic>?) ?? {};

  List<Map<String, String>> _sessionRows() {
    final sessions = List<Map<String, dynamic>>.from(
      _report['sessions'] as List? ?? const [],
    );
    final recordsBySession = (_report['records_by_session'] as Map?) ?? {};
    final fmt = DateFormat('d MMM y');
    final rows = <Map<String, String>>[];
    for (final s in sessions) {
      final type = '${s['event_type'] ?? 'other'}';
      if (_typeFilter != null && type != _typeFilter) continue;
      final records = List<Map<String, dynamic>>.from(
        recordsBySession['${s['id']}'] as List? ?? const [],
      );
      final rate = records.isEmpty
          ? 0.0
          : records
                    .where(
                      (r) => r['status'] == 'present' || r['status'] == 'late',
                    )
                    .length /
                records.length *
                100;
      rows.add({
        'date': fmt.format(
          DateTime.tryParse('${s['date'] ?? ''}') ?? DateTime.now(),
        ),
        'type': context.tr('attType_$type'),
        'rate': '${rate.round()}%',
      });
    }
    return rows;
  }

  List<Map<String, String>> _memberRows() {
    final memberAttendance = (_report['member_attendance'] as Map?) ?? {};
    final rows = <Map<String, String>>[];
    for (final entry in memberAttendance.values) {
      final data = Map<String, dynamic>.from(entry as Map);
      final memberData = data['member_data'] as Map?;
      final userData = memberData?['users'] as Map?;
      final name = '${userData?['full_name'] ?? ''}';
      final reg = '${memberData?['registration_number'] ?? ''}';
      rows.add({
        'name': name,
        'registration': reg,
        'present': '${data['present'] ?? 0}',
        'late': '${data['late'] ?? 0}',
        'absent': '${data['absent'] ?? 0}',
        'excused': '${data['excused'] ?? 0}',
        'rate': '${((data['attendance_rate'] ?? 0.0) as num).round()}%',
      });
    }
    rows.sort(
      (a, b) => a['name']!.toLowerCase().compareTo(b['name']!.toLowerCase()),
    );
    return rows;
  }

  Future<void> _export(String kind) async {
    final breakdown = Map<String, int>.from(
      _summary['event_type_breakdown'] as Map? ?? const {},
    );
    final sections = attendanceReportSections(
      totalSessions: (_summary['total_sessions'] ?? 0) as int,
      avgAttendanceRate: ((_summary['avg_attendance_rate'] ?? 0.0) as num)
          .toDouble(),
      eventTypeBreakdown: breakdown,
      sessions: _sessionRows(),
      members: _memberRows(),
      t: context.tr,
    );
    final title =
        '${context.tr('reportAttendanceReportTitle')}: ${widget.choir.name}';
    final saved = await saveSections(
      kind: kind,
      fileName:
          'attendance_report_${DateFormat('yyyyMMdd').format(_range.from)}',
      title: title,
      subtitle: _periodText,
      period: _periodText,
      currency: '',
      sections: sections,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: saved == null ? AppColors.error : AppColors.success,
        content: Text(
          saved == null
              ? context.tr('ctExportFailed')
              : context.tr('ctExported'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RColors.bg,
      appBar: AppBar(
        title: Text(context.tr('reportAttendanceReportTitle')),
        backgroundColor: RColors.navy,
        foregroundColor: Colors.white,
        actions: [
          if (!_loading && _error == null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              onSelected: _export,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: Text(context.tr('reportExportAsPdf')),
                ),
                PopupMenuItem(
                  value: 'xlsx',
                  child: Text(context.tr('reportExportAsExcel')),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: Text(context.tr('reportExportAsCsv')),
                ),
              ],
            ),
        ],
      ),
      body: PageColumn(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _controls(),
              const SizedBox(height: 12),
              if (_loading)
                const RLoadingState()
              else if (_error != null)
                RErrorState(message: _error!, onRetry: _load)
              else if ((_summary['total_sessions'] ?? 0) == 0)
                REmptyState(message: context.tr('reportNoDataAvailable'))
              else
                ..._content(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in const [
              ReportPeriod.thisMonth,
              ReportPeriod.lastMonth,
              ReportPeriod.thisYear,
            ])
              RChip(
                label: context.tr('trPeriod_${p.name}'),
                selected: _period == p,
                onTap: () {
                  setState(() => _period = p);
                  _load();
                },
              ),
            RChip(
              label: _period == ReportPeriod.custom
                  ? _periodText
                  : context.tr('trPeriod_custom'),
              icon: Icons.date_range,
              selected: _period == ReportPeriod.custom,
              onTap: _pickCustom,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _periodText,
          style: const TextStyle(fontSize: 12, color: RColors.mute),
        ),
      ],
    );
  }

  List<Widget> _content() {
    final totalSessions = (_summary['total_sessions'] ?? 0) as int;
    final avgRate = ((_summary['avg_attendance_rate'] ?? 0.0) as num)
        .toDouble();
    final breakdown = Map<String, int>.from(
      _summary['event_type_breakdown'] as Map? ?? const {},
    );
    final types = breakdown.keys.toList();

    return [
      RCard(
        gradient: RColors.hero,
        child: RStatRow(
          stats: [
            RStat(
              label: context.tr('attRptSessions'),
              value: '$totalSessions',
              big: true,
              onSurfaceDark: true,
            ),
            RStat(
              label: context.tr('reportAttendanceRateLabel'),
              value: '${avgRate.round()}%',
              big: true,
              onSurfaceDark: true,
            ),
          ],
        ),
      ),
      if (breakdown.isNotEmpty)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('attRptEventType'),
                icon: Icons.event_outlined,
              ),
              RBarChart(
                items: [
                  for (final e in breakdown.entries)
                    RChartItem(
                      key: e.key,
                      label: context.tr('attType_${e.key}'),
                      value: e.value.toDouble(),
                      valueLabel: '${e.value}',
                    ),
                ],
                colorOf: (i) => categoryColor(i.key ?? i.label, types),
                onTapItem: (i) => setState(
                  () => _typeFilter = _typeFilter == i.key ? null : i.key,
                ),
              ),
            ],
          ),
        ),
      RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RSectionTitle(
              title: context.tr('attRptSessions'),
              icon: Icons.calendar_month_outlined,
              trailing: _typeFilter != null
                  ? TextButton(
                      onPressed: () => setState(() => _typeFilter = null),
                      child: Text(context.tr('reportClearFilter')),
                    )
                  : null,
            ),
            RDataTable(
              headers: [
                context.tr('date'),
                context.tr('frType'),
                context.tr('reportAttendanceRateLabel'),
              ],
              rows: [
                for (final s in _sessionRows())
                  [s['date']!, s['type']!, s['rate']!],
              ],
              emptyMessage: context.tr('reportNoDataAvailable'),
            ),
          ],
        ),
      ),
      RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RSectionTitle(
              title: context.tr('members'),
              icon: Icons.groups_outlined,
            ),
            RDataTable(
              headers: [
                context.tr('ysMember'),
                context.tr('memberIdLabel'),
                context.tr('attRptPresent'),
                context.tr('attRptLate'),
                context.tr('attRptAbsent'),
                context.tr('attExcused'),
                context.tr('reportAttendanceRateLabel'),
              ],
              numericColumns: const {2, 3, 4, 5, 6},
              rows: [
                for (final m in _memberRows())
                  [
                    m['name']!,
                    m['registration']!,
                    m['present']!,
                    m['late']!,
                    m['absent']!,
                    m['excused']!,
                    m['rate']!,
                  ],
              ],
              emptyMessage: context.tr('reportNoDataAvailable'),
            ),
          ],
        ),
      ),
    ];
  }
}
