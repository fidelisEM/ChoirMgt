import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/financial_report_model.dart';
import '../../services/report_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../utils/report_period.dart';
import '../../widgets/page_column.dart';
import '../../widgets/report_ui.dart';
import 'attendance_report_screen.dart';
import 'financial_report_screen.dart';
import 'membership_report_screen.dart';
import 'overview_report_screen.dart';

/// Reports & Analytics: a choir and a period, a few headline numbers, and
/// the four reports — Choir Overview, Financial, Membership, Attendance —
/// each with its own filters, charts and tables.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _service = ReportService();
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _custom;
  bool _loadingChoirs = false;
  bool _loadingPreview = false;
  Map<String, dynamic> _preview = {};
  String _currency = 'TZS';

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadChoirs());
  }

  Future<void> _loadChoirs() async {
    setState(() => _loadingChoirs = true);
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final authController = Provider.of<AuthController>(context, listen: false);
    try {
      if (authController.currentUser != null) {
        if (authController.currentUser!.isAdmin) {
          await choirController.loadChoirs(adminView: true);
        } else {
          await choirController.loadChoirs(
            userId: authController.currentUser!.id,
            adminView: false,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _loadingChoirs = false);
    }
    if (mounted) await _loadPreview();
  }

  Future<void> _loadPreview() async {
    final choir = Provider.of<ChoirController>(
      context,
      listen: false,
    ).selectedChoir;
    if (choir == null) return;
    setState(() => _loadingPreview = true);
    final r = _range;
    final report = await _service.generateChoirOverviewReport(
      choirId: choir.id,
      fromDate: r.from,
      toDate: r.to,
    );
    if (!mounted) return;
    final currencies = List<String>.from(
      report['currencies'] as List? ?? const [],
    );
    setState(() {
      _loadingPreview = false;
      _preview = report;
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
    await _loadPreview();
  }

  Future<void> _open(Widget Function() screen) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen()));
  }

  @override
  Widget build(BuildContext context) {
    final choirController = context.watch<ChoirController>();
    return Scaffold(
      backgroundColor: RColors.bg,
      appBar: AppBar(
        title: Text(context.tr('reportScreenTitle')),
        backgroundColor: RColors.navy,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: RefreshIndicator(
          onRefresh: _loadPreview,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _choirSelector(choirController),
              const SizedBox(height: 12),
              _periodSelector(),
              const SizedBox(height: 16),
              if (choirController.selectedChoir == null)
                REmptyState(
                  message: context.tr('reportSelectChoirPrompt'),
                  icon: Icons.insert_chart_outlined_rounded,
                )
              else ...[
                _summaryCards(),
                const SizedBox(height: 18),
                Text(
                  context.tr('reportCategoriesLabel'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: RColors.ink,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                _categoryTiles(choirController),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _choirSelector(ChoirController choirController) {
    if (_loadingChoirs) {
      return const RCard(child: RLoadingState());
    }
    if (choirController.choirs.isEmpty) {
      return RCard(
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: RColors.gold),
            const SizedBox(width: 12),
            Expanded(child: Text(context.tr('reportNoChoirsAvailable'))),
            TextButton(
              onPressed: _loadChoirs,
              child: Text(context.tr('retry')),
            ),
          ],
        ),
      );
    }
    return RCard(
      margin: EdgeInsets.zero,
      child: DropdownButtonHideUnderline(
        child: DropdownButtonFormField<String>(
          initialValue: choirController.selectedChoir?.id,
          decoration: InputDecoration(
            labelText: context.tr('reportSelectChoirLabel'),
            labelStyle: const TextStyle(fontSize: 13, color: RColors.mute),
            border: InputBorder.none,
            prefixIcon: const Icon(
              Icons.groups_2_outlined,
              color: RColors.navy,
            ),
          ),
          isExpanded: true,
          items: [
            for (final choir in choirController.choirs)
              DropdownMenuItem(value: choir.id, child: Text(choir.name)),
          ],
          onChanged: (value) {
            if (value == null) return;
            final choir = choirController.choirs.firstWhere(
              (c) => c.id == value,
            );
            choirController.selectChoir(choir);
            _loadPreview();
          },
          validator: (value) =>
              value == null ? context.tr('reportPleaseSelectChoir') : null,
        ),
      ),
    );
  }

  Widget _periodSelector() {
    final currencies = List<String>.from(
      _preview['currencies'] as List? ?? const [],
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
                  _loadPreview();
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
          const SizedBox(height: 8),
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

  Widget _summaryCards() {
    if (_loadingPreview) return const RCard(child: RLoadingState());

    final membership = (_preview['membership'] as Map?) ?? {};
    final attendance = (_preview['attendance'] as Map?) ?? {};
    final detail = _preview['detailed_data'] as Map?;
    final financial = detail?['financial'] as Map?;
    final byCurrency =
        financial?['by_currency'] as Map<String, CurrencyFinancials>?;
    final f = byCurrency?[_currency];
    final membershipDetail = detail?['membership'] as Map?;
    final balanceByCurrency = membershipDetail?['by_currency'] as Map?;
    final balance = balanceByCurrency?[_currency];

    final totalMembers = (membership['total_members'] ?? 0) as int;
    final avgAttendance = ((attendance['avg_attendance_rate'] ?? 0.0) as num)
        .toDouble();
    final received = f?.completedAmount ?? 0.0;
    final outstanding = balance == null
        ? 0.0
        : (balance['outstanding'] as num).toDouble();

    return RCard(
      gradient: RColors.hero,
      child: RStatRow(
        stats: [
          RStat(
            label: context.tr('totalMembers'),
            value: '$totalMembers',
            big: true,
            onSurfaceDark: true,
          ),
          RStat(
            label: context.tr('reportAvgAttendanceLabel'),
            value: '${avgAttendance.round()}%',
            big: true,
            onSurfaceDark: true,
          ),
          RStat(
            label: context.tr('reportTotalRevenueLabel'),
            value: formatMoney(received, _currency),
            big: true,
            onSurfaceDark: true,
          ),
          RStat(
            label: context.tr('ctOutstanding'),
            value: formatMoney(outstanding, _currency),
            big: true,
            onSurfaceDark: true,
          ),
        ],
      ),
    );
  }

  Widget _categoryTiles(ChoirController choirController) {
    final choir = choirController.selectedChoir!;
    final membership = (_preview['membership'] as Map?) ?? {};
    final attendance = (_preview['attendance'] as Map?) ?? {};
    final detail = _preview['detailed_data'] as Map?;
    final financial = detail?['financial'] as Map?;
    final byCurrency =
        financial?['by_currency'] as Map<String, CurrencyFinancials>?;
    final f = byCurrency?[_currency];

    final tiles = [
      (
        title: context.tr('reportChoirOverviewTitle'),
        description: context.tr('reportChoirOverviewDescription'),
        icon: Icons.analytics_outlined,
        color: RColors.navy,
        preview: context.tr('reportHealthScoreTitle'),
        onTap: () => _open(() => OverviewReportScreen(choir: choir)),
      ),
      (
        title: context.tr('reportFinancialReportTitle'),
        description: context.tr('reportFinancialReportDescription'),
        icon: Icons.attach_money,
        color: RColors.gold,
        preview: f == null
            ? context.tr('reportNoPaymentDataFound')
            : formatMoney(f.completedAmount, _currency),
        onTap: () => _open(() => FinancialReportScreen(choir: choir)),
      ),
      (
        title: context.tr('reportMembershipReportTitle'),
        description: context.tr('reportMembershipReportDescription'),
        icon: Icons.people_outline,
        color: RColors.series[0],
        preview: '${membership['total_members'] ?? 0} ${context.tr('members')}',
        onTap: () => _open(() => MembershipReportScreen(choir: choir)),
      ),
      (
        title: context.tr('reportAttendanceReportTitle'),
        description: context.tr('reportAttendanceReportDescription'),
        icon: Icons.check_circle_outline,
        color: RColors.series[2],
        preview:
            '${((attendance['avg_attendance_rate'] ?? 0.0) as num).round()}%',
        onTap: () => _open(() => AttendanceReportScreen(choir: choir)),
      ),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth > 760 ? 2 : 1;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: columns == 2 ? 2.4 : 3.4,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          children: [
            for (final tile in tiles)
              RCard(
                margin: EdgeInsets.zero,
                accent: tile.color,
                onTap: tile.onTap,
                child: Row(
                  children: [
                    Icon(tile.icon, size: 30, color: tile.color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            tile.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: RColors.ink,
                            ),
                          ),
                          Text(
                            tile.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: RColors.mute,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tile.preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: tile.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: RColors.mute),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
