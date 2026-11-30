import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/report_service.dart';
import '../../services/sheet_export.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../utils/membership_report_sheet.dart';
import '../../utils/month_labels.dart';
import '../../utils/report_period.dart';
import '../../widgets/page_column.dart';
import '../../widgets/report_ui.dart';

/// Who belongs to the choir: how many, by status, how membership has grown
/// month by month, and what members owe in each currency they have ever
/// been asked to pay in — worked out the same way the Treasurer Report does,
/// never from the old per-member stored balance.
class MembershipReportScreen extends StatefulWidget {
  const MembershipReportScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<MembershipReportScreen> createState() => _MembershipReportScreenState();
}

class _MembershipReportScreenState extends State<MembershipReportScreen> {
  final _service = ReportService();
  ReportPeriod _period = ReportPeriod.thisYear;
  DateTimeRange? _custom;
  Map<String, dynamic> _report = {};
  String _currency = 'TZS';
  String? _statusFilter;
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
    final report = await _service.generateMembershipReport(
      choirId: widget.choir.id,
      fromDate: r.from,
      toDate: r.to,
      membershipFilter: 'all',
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
      _statusFilter = null;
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

  Map<String, dynamic> get _summary =>
      (_report['summary'] as Map<String, dynamic>?) ?? {};

  ({double due, double paid, double outstanding})? get _balance {
    final byCurrency = _report['by_currency'] as Map?;
    final entry = byCurrency?[_currency];
    if (entry == null) return null;
    return (
      due: (entry['due'] as num).toDouble(),
      paid: (entry['paid'] as num).toDouble(),
      outstanding: (entry['outstanding'] as num).toDouble(),
    );
  }

  List<Map<String, dynamic>> get _members =>
      List<Map<String, dynamic>>.from(_report['members'] as List? ?? const []);

  List<Map<String, String>> _membersAsRows() => [
    for (final m in _members)
      {
        'name': '${(m['users'] as Map?)?['full_name'] ?? ''}',
        'registration': '${m['registration_number'] ?? ''}',
        'status': '${m['status'] ?? ''}',
        'joined': DateFormat('d MMM y').format(
          DateTime.tryParse('${m['join_date'] ?? ''}') ?? DateTime.now(),
        ),
      },
  ];

  Future<void> _export(String kind) async {
    final balance = _balance;
    final sections = membershipReportSections(
      totalMembers: _summary['total_members'] ?? 0,
      activeMembers: _summary['active_members'] ?? 0,
      inactiveMembers: _summary['inactive_members'] ?? 0,
      suspendedMembers: _summary['suspended_members'] ?? 0,
      growthByMonth: Map<String, int>.from(
        _report['growth_data'] as Map? ?? const {},
      ),
      members: _membersAsRows(),
      balance: balance,
      currency: _currency,
      t: context.tr,
    );
    final title =
        '${context.tr('reportMembershipReportTitle')}: ${widget.choir.name}';
    final saved = await saveSections(
      kind: kind,
      fileName:
          'membership_report_${DateFormat('yyyyMMdd').format(_range.from)}',
      title: title,
      subtitle: '$_periodText · $_currency',
      period: _periodText,
      currency: _currency,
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
        title: Text(context.tr('reportMembershipReportTitle')),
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
              else if (_summary['total_members'] == 0)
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
    final summary = _summary;
    final total = (summary['total_members'] ?? 0) as int;
    final active = (summary['active_members'] ?? 0) as int;
    final inactive = (summary['inactive_members'] ?? 0) as int;
    final suspended = (summary['suspended_members'] ?? 0) as int;
    final growth = Map<String, dynamic>.from(
      _report['growth_data'] as Map? ?? const {},
    );
    final months = growth.keys.toList()..sort();
    final balance = _balance;

    var rows = _membersAsRows();
    if (_statusFilter != null) {
      rows = rows.where((m) => m['status'] == _statusFilter).toList();
    }

    return [
      RCard(
        gradient: RColors.hero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RStat(
              label: context.tr('totalMembers'),
              value: '$total',
              big: true,
              onSurfaceDark: true,
            ),
            const SizedBox(height: 14),
            RStatRow(
              stats: [
                RStat(
                  label: context.tr('active'),
                  value: '$active',
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('inactive'),
                  value: '$inactive',
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('reportSuspendedFilter'),
                  value: '$suspended',
                  onSurfaceDark: true,
                ),
              ],
            ),
          ],
        ),
      ),
      RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RSectionTitle(
              title: context.tr('reportMembershipFilterLabel'),
              icon: Icons.people_outline,
            ),
            RBarChart(
              items: [
                RChartItem(
                  key: 'active',
                  label: context.tr('active'),
                  value: active.toDouble(),
                  valueLabel: '$active',
                ),
                RChartItem(
                  key: 'inactive',
                  label: context.tr('inactive'),
                  value: inactive.toDouble(),
                  valueLabel: '$inactive',
                ),
                RChartItem(
                  key: 'suspended',
                  label: context.tr('reportSuspendedFilter'),
                  value: suspended.toDouble(),
                  valueLabel: '$suspended',
                ),
              ],
              colorOf: (i) => switch (i.key) {
                'active' => AppColors.success,
                'suspended' => AppColors.error,
                _ => RColors.navyMute,
              },
              onTapItem: (i) => setState(
                () => _statusFilter = _statusFilter == i.key ? null : i.key,
              ),
            ),
          ],
        ),
      ),
      if (months.length > 1)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('mrGrowth'),
                icon: Icons.trending_up,
              ),
              RBarChart(
                items: [
                  for (final m in months)
                    RChartItem(
                      label: monthLabel(m),
                      value: (growth[m] as num).toDouble(),
                      valueLabel: '${growth[m]}',
                    ),
                ],
              ),
            ],
          ),
        ),
      if (balance != null)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('reportFinancialReportTitle'),
                icon: Icons.attach_money,
              ),
              RStatRow(
                stats: [
                  RStat(
                    label: context.tr('trAsked'),
                    value: formatMoney(balance.due, _currency),
                  ),
                  RStat(
                    label: context.tr('frCompleted'),
                    value: formatMoney(balance.paid, _currency),
                  ),
                  RStat(
                    label: context.tr('ctOutstanding'),
                    value: formatMoney(balance.outstanding, _currency),
                    color: balance.outstanding > 0
                        ? AppColors.error
                        : AppColors.success,
                  ),
                ],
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
              trailing: _statusFilter != null
                  ? TextButton(
                      onPressed: () => setState(() => _statusFilter = null),
                      child: Text(context.tr('reportClearFilter')),
                    )
                  : null,
            ),
            RDataTable(
              headers: [
                context.tr('ysMember'),
                context.tr('memberIdLabel'),
                context.tr('status'),
                context.tr('mrJoined'),
              ],
              rows: [
                for (final m in rows)
                  [m['name']!, m['registration']!, m['status']!, m['joined']!],
              ],
              emptyMessage: context.tr('reportNoDataAvailable'),
            ),
          ],
        ),
      ),
    ];
  }
}
