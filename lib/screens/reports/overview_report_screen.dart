import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/financial_report_model.dart';
import '../../models/models.dart';
import '../../services/report_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../utils/report_period.dart';
import '../../widgets/page_column.dart';
import '../../widgets/report_ui.dart';
import 'attendance_report_screen.dart';
import 'financial_report_screen.dart';
import 'membership_report_screen.dart';

/// Everything about the choir at a glance for a period: members, attendance
/// and money, each a tap away from its own full report. The money figures
/// are for one currency at a time, like every other Reports screen.
class OverviewReportScreen extends StatefulWidget {
  const OverviewReportScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<OverviewReportScreen> createState() => _OverviewReportScreenState();
}

class _OverviewReportScreenState extends State<OverviewReportScreen> {
  final _service = ReportService();
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _custom;
  Map<String, dynamic> _report = {};
  String _currency = 'TZS';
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
    final report = await _service.generateChoirOverviewReport(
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
    final currencies = List<String>.from(
      report['currencies'] as List? ?? const [],
    );
    setState(() {
      _loading = false;
      _report = report;
      if (!currencies.contains(_currency)) {
        _currency = currencies.isEmpty ? 'TZS' : currencies.first;
      }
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

  Map<String, dynamic> get _membership =>
      (_report['membership'] as Map<String, dynamic>?) ?? {};
  Map<String, dynamic> get _attendance =>
      (_report['attendance'] as Map<String, dynamic>?) ?? {};

  CurrencyFinancials? get _financial {
    final detail = _report['detailed_data'] as Map?;
    final financial = detail?['financial'] as Map?;
    final byCurrency =
        financial?['by_currency'] as Map<String, CurrencyFinancials>?;
    return byCurrency?[_currency];
  }

  ({double due, double paid, double outstanding})? get _balance {
    final detail = _report['detailed_data'] as Map?;
    final membership = detail?['membership'] as Map?;
    final byCurrency = membership?['by_currency'] as Map?;
    final entry = byCurrency?[_currency];
    if (entry == null) return null;
    return (
      due: (entry['due'] as num).toDouble(),
      paid: (entry['paid'] as num).toDouble(),
      outstanding: (entry['outstanding'] as num).toDouble(),
    );
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RColors.bg,
      appBar: AppBar(
        title: Text(context.tr('reportChoirOverviewTitle')),
        backgroundColor: RColors.navy,
        foregroundColor: Colors.white,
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
              else
                ..._content(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    final currencies = List<String>.from(
      _report['currencies'] as List? ?? const [],
    );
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
        if (currencies.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final c in currencies)
                RChip(
                  label: c,
                  selected: _currency == c,
                  onTap: () => setState(() => _currency = c),
                ),
            ],
          ),
        ],
        const SizedBox(height: 6),
        Text(
          _periodText,
          style: const TextStyle(fontSize: 12, color: RColors.mute),
        ),
      ],
    );
  }

  List<Widget> _content() {
    final totalMembers = (_membership['total_members'] ?? 0) as int;
    final activeMembers = (_membership['active_members'] ?? 0) as int;
    final avgAttendance = ((_attendance['avg_attendance_rate'] ?? 0.0) as num)
        .toDouble();
    final totalSessions = (_attendance['total_sessions'] ?? 0) as int;
    final financial = _financial;
    final balance = _balance;

    final memberEngagement = totalMembers > 0
        ? activeMembers / totalMembers * 100
        : 0.0;
    final financialScore = financial?.collectionRate ?? 0.0;
    final overallScore =
        ((memberEngagement + avgAttendance + financialScore) / 3).clamp(
          0.0,
          100.0,
        );

    return [
      RCard(
        gradient: RColors.hero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.choir.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                RStat(
                  label: context.tr('reportHealthScoreTitle'),
                  value: '${overallScore.round()}%',
                  big: true,
                  onSurfaceDark: true,
                ),
              ],
            ),
            const SizedBox(height: 14),
            RStatRow(
              stats: [
                RStat(
                  label: context.tr('totalMembers'),
                  value: '$totalMembers',
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('reportAvgAttendanceLabel'),
                  value: '${avgAttendance.round()}%',
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('reportTotalRevenueLabel'),
                  value: formatMoney(
                    financial?.completedAmount ?? 0,
                    _currency,
                  ),
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('ctOutstanding'),
                  value: formatMoney(balance?.outstanding ?? 0, _currency),
                  onSurfaceDark: true,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('ovCurrencyNote'),
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ),
      RCard(
        onTap: () => _open(MembershipReportScreen(choir: widget.choir)),
        child: Row(
          children: [
            const Icon(Icons.people_outline, color: RColors.navy, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('reportMembershipReportTitle'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: RColors.ink,
                    ),
                  ),
                  Text(
                    '$totalMembers ${context.tr('members')} · $activeMembers ${context.tr('active')}',
                    style: const TextStyle(fontSize: 12, color: RColors.mute),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: RColors.mute),
          ],
        ),
      ),
      RCard(
        onTap: () => _open(AttendanceReportScreen(choir: widget.choir)),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: AppColors.success,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('reportAttendanceReportTitle'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: RColors.ink,
                    ),
                  ),
                  Text(
                    '$totalSessions ${context.tr('attRptSessions')} · ${avgAttendance.round()}%',
                    style: const TextStyle(fontSize: 12, color: RColors.mute),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: RColors.mute),
          ],
        ),
      ),
      RCard(
        onTap: () => _open(FinancialReportScreen(choir: widget.choir)),
        child: Row(
          children: [
            const Icon(Icons.attach_money, color: RColors.gold, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('reportFinancialReportTitle'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: RColors.ink,
                    ),
                  ),
                  Text(
                    financial == null
                        ? context.tr('reportNoPaymentDataFound')
                        : '${formatMoney(financial.completedAmount, _currency)} · ${financial.collectionRate.round()}%',
                    style: const TextStyle(fontSize: 12, color: RColors.mute),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: RColors.mute),
          ],
        ),
      ),
    ];
  }
}
