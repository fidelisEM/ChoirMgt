import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../models/finance_model.dart';
import '../../models/models.dart';
import '../../models/treasurer_report_model.dart';
import '../../services/export_service.dart';
import '../../services/finance_service.dart';
import '../../services/treasurer_report_pdf.dart';
import '../../services/treasurer_report_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../utils/report_period.dart';
import '../../utils/spreadsheet_io.dart';
import '../../utils/treasurer_report_sheet.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'create_contribution_screen.dart' show scopeLevelLabel;
import 'payment_review_screen.dart';

/// The treasurer's financial report: what was received in a period (from
/// members and from choirs, kept apart), how much of it counted towards
/// contributions, what is still owed and by whom, and what was reversed or is
/// waiting for review. A Treasurer of a wider unit sees the whole unit.
/// Figures come from the actual records; amounts are never added across
/// currencies. The report can be saved as Excel, CSV or PDF.
class TreasurerReportScreen extends StatefulWidget {
  const TreasurerReportScreen({
    super.key,
    required this.choir,
    required this.levels,
    this.initialLevel,
  });

  final ChoirModel choir;
  final List<String> levels;
  final String? initialLevel;

  @override
  State<TreasurerReportScreen> createState() => _TreasurerReportScreenState();
}

class _TreasurerReportScreenState extends State<TreasurerReportScreen> {
  final _service = TreasurerReportService();
  late String _level =
      widget.initialLevel != null && widget.levels.contains(widget.initialLevel)
      ? widget.initialLevel!
      : widget.levels.first;
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _custom;
  TreasurerReport? _report;
  ExpenseTotals _spent = ExpenseTotals.empty;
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
    final result = await _service.load(
      anchorChoir: widget.choir.id,
      level: _level,
      from: r.from,
      to: r.to,
    );
    final spent = await FinanceService().totals(
      anchorChoir: widget.choir.id,
      level: _level,
      from: r.from,
      to: r.to,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _spent = spent;
      _report = result.report;
      _error = result.error;
      final report = result.report;
      if (report != null &&
          report.currencies.isNotEmpty &&
          !report.currencies.contains(_currency)) {
        _currency = report.currencies.first;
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

  String get _periodText {
    final r = _range;
    final f = DateFormat('d MMM y');
    return '${f.format(r.from)} – ${f.format(r.to)}';
  }

  String get _title =>
      '${context.tr('trTitle')}: ${scopeLevelLabel(context, _level)}';

  List<ReportSection> _sections(TreasurerReport r) =>
      reportSections(r, _currency, context.tr, spent: _spent);

  Future<void> _export(TreasurerReport r, String kind) async {
    final sections = _sections(r);
    final stacked = stackedSheet(
      title: '${_title} · ${widget.choir.name}',
      period: _periodText,
      currency: _currency,
      sections: sections,
    );
    final name =
        'treasurer_report_${DateFormat('yyyyMMdd').format(_range.from)}_$_currency';
    final export = ExportService();
    String? saved;
    if (kind == 'pdf') {
      saved = await export.saveBytes(
        await buildTreasurerReportPdf(
          title: _title,
          subtitle: '${widget.choir.name} · $_periodText · $_currency',
          sections: sections,
          generated: DateFormat('d MMM y HH:mm').format(DateTime.now()),
        ),
        '$name.pdf',
      );
    } else if (kind == 'xlsx') {
      saved = await export.saveBytes(
        encodeXlsx(context.tr('trTitle'), stacked.rows),
        '$name.xlsx',
      );
    } else {
      String cell(String v) =>
          v.contains(RegExp(r'[",\n]')) ? '"${v.replaceAll('"', '""')}"' : v;
      saved = await export.saveBytes(
        Uint8List.fromList(
          utf8.encode(
            stacked.rows.map((x) => x.map(cell).join(',')).join('\n'),
          ),
        ),
        '$name.csv',
      );
    }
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
    final report = _report;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('trTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        actions: [
          if (report != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              tooltip: context.tr('trExport'),
              onSelected: (v) => _export(report, v),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: Text(context.tr('trExportPdf')),
                ),
                PopupMenuItem(
                  value: 'xlsx',
                  child: Text(context.tr('ctExportExcel')),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: Text(context.tr('ctExportCsv')),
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
              _controls(report),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(color: Sky.strong),
                  ),
                )
              else if (_error != null)
                SkyCard(accent: AppColors.error, child: Text(_error!))
              else if (report != null)
                ..._body(report),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(TreasurerReport? report) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.levels.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final l in widget.levels)
                SkyChip(
                  label: scopeLevelLabel(context, l),
                  icon: Icons.account_tree_outlined,
                  selected: _level == l,
                  onTap: () {
                    setState(() => _level = l);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in const [
              ReportPeriod.thisMonth,
              ReportPeriod.lastMonth,
              ReportPeriod.thisYear,
            ])
              SkyChip(
                label: context.tr('trPeriod_${p.name}'),
                selected: _period == p,
                onTap: () {
                  setState(() => _period = p);
                  _load();
                },
              ),
            SkyChip(
              label: _period == ReportPeriod.custom
                  ? _periodText
                  : context.tr('trPeriod_custom'),
              icon: Icons.date_range,
              selected: _period == ReportPeriod.custom,
              onTap: _pickCustom,
            ),
          ],
        ),
        if (report != null && report.currencies.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final c in report.currencies)
                SkyChip(
                  label: c,
                  selected: _currency == c,
                  onTap: () => setState(() => _currency = c),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          '$_periodText · ${_level == 'choir' || report == null ? widget.choir.name : '${report.choirs} ${context.tr('ctChoirsShort')}'}',
          style: const TextStyle(fontSize: 12, color: Sky.mute),
        ),
      ],
    );
  }

  List<Widget> _body(TreasurerReport r) {
    final m = r.memberReceived
        .where((x) => x.currency == _currency)
        .firstOrNull;
    final c = r.choirReceived.where((x) => x.currency == _currency).firstOrNull;
    final owedMembers = r.memberContributions
        .where((x) => x.currency == _currency)
        .fold<double>(0, (s, x) => s + x.outstanding);
    final owedChoirs = r.choirContributions
        .where((x) => x.currency == _currency)
        .fold<double>(0, (s, x) => s + x.outstanding);
    final due = [...r.memberContributions, ...r.choirContributions]
        .where((x) => x.currency == _currency)
        .fold<double>(0, (s, x) => s + x.due);
    final paid = [...r.memberContributions, ...r.choirContributions]
        .where((x) => x.currency == _currency)
        .fold<double>(0, (s, x) => s + x.paid);
    final reversed = [...r.memberReversed, ...r.choirReversed]
        .where((x) => x.currency == _currency)
        .fold<double>(0, (s, x) => s + x.amount);
    final review = r.review.where((x) => x.currency == _currency).firstOrNull;
    final months = r.memberByMonth
        .where((x) => x.currency == _currency)
        .toList();
    final top = months.fold<double>(0, (s, x) => x.amount > s ? x.amount : s);

    Widget statBox(String label, String value, {Color? color}) =>
        SkyStat(label: label, value: value, color: color ?? Sky.ink);

    return [
      SkyCard(
        gradient: Sky.hero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('trFromMembers'),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
            const SizedBox(height: 6),
            SkyStat(
              label: context.tr('trReceivedAmount'),
              value: formatMoney(m?.received ?? 0, _currency),
              big: true,
            ),
            const SizedBox(height: 10),
            SkyStatRow(
              stats: [
                statBox(
                  context.tr('trCounted'),
                  formatMoney(m?.counted ?? 0, _currency),
                  color: AppColors.success,
                ),
                statBox(
                  context.tr('trNotCounted'),
                  formatMoney(m?.notCounted ?? 0, _currency),
                ),
                statBox(context.tr('trPayments'), '${m?.payments ?? 0}'),
              ],
            ),
          ],
        ),
      ),
      if (c != null)
        SkyCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('trFromChoirs'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Sky.ink,
                ),
              ),
              const SizedBox(height: 6),
              SkyStat(
                label: context.tr('trReceivedAmount'),
                value: formatMoney(c.received, _currency),
                big: true,
              ),
              const SizedBox(height: 10),
              SkyStatRow(
                stats: [
                  statBox(
                    context.tr('trCounted'),
                    formatMoney(c.counted, _currency),
                    color: AppColors.success,
                  ),
                  statBox(
                    context.tr('trNotCounted'),
                    formatMoney(c.notCounted, _currency),
                  ),
                  statBox(context.tr('trPayments'), '${c.payments}'),
                ],
              ),
            ],
          ),
        ),
      if ((_spent.byCurrency[_currency] ?? 0) > 0)
        SkyCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('trMoneyOut'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Sky.ink,
                ),
              ),
              const SizedBox(height: 6),
              SkyStat(
                label: context.tr('trSpent'),
                value: formatMoney(
                  _spent.byCurrency[_currency] ?? 0,
                  _currency,
                ),
                color: AppColors.error,
                big: true,
              ),
              const SizedBox(height: 8),
              Text(
                '${context.tr('trNet')}: ${formatMoney((m?.received ?? 0) - (_spent.byCurrency[_currency] ?? 0), _currency)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                context.tr('trNetNote'),
                style: const TextStyle(fontSize: 11, color: Sky.mute),
              ),
            ],
          ),
        ),
      SkyCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('trStillOwed'),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
            const SizedBox(height: 6),
            SkyStat(
              label: context.tr('ctOutstanding'),
              value: formatMoney(owedMembers + owedChoirs, _currency),
              color: owedMembers + owedChoirs > 0
                  ? AppColors.error
                  : AppColors.success,
              big: true,
            ),
            const SizedBox(height: 8),
            SkyProgress(value: due <= 0 ? 0 : paid / due, height: 10),
            const SizedBox(height: 4),
            Text(
              '${context.tr('trCollected')}: ${due <= 0 ? 0 : (paid / due * 100).round()}%  ·  ${formatMoney(paid, _currency)} / ${formatMoney(due, _currency)}',
              style: const TextStyle(fontSize: 12, color: Sky.mute),
            ),
            if (c != null || r.choirContributions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${context.tr('trFromMembers')}: ${formatMoney(owedMembers, _currency)}  ·  ${context.tr('trFromChoirs')}: ${formatMoney(owedChoirs, _currency)}',
                  style: const TextStyle(fontSize: 12, color: Sky.mute),
                ),
              ),
          ],
        ),
      ),
      if (review != null)
        SkyCard(
          accent: AppColors.warning,
          onTap: () => Get.to(() => const PaymentReviewScreen()),
          child: Row(
            children: [
              const Icon(Icons.fact_check_outlined, color: Color(0xFFB45309)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${review.payments} ${context.tr('trToReview')}: ${formatMoney(review.amount, _currency)}',
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      if (reversed > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            '${context.tr('trReversed')}: ${formatMoney(reversed, _currency)}  (${context.tr('trNotInReceived')})',
            style: const TextStyle(fontSize: 12, color: AppColors.error),
          ),
        ),
      if (months.length > 1)
        SkyCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('trByMonth'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Sky.ink,
                ),
              ),
              const SizedBox(height: 8),
              for (final x in months)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 64,
                        child: Text(
                          x.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Expanded(
                        child: SkyProgress(
                          value: top <= 0 ? 0 : x.amount / top,
                          height: 12,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMoney(x.amount, _currency),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      for (final s in _sections(r).where(
        (s) =>
            s.title != context.tr('trReceived') &&
            s.title != context.tr('trByMonth'),
      ))
        SkyCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Sky.ink,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 34,
                  dataRowMinHeight: 30,
                  dataRowMaxHeight: 40,
                  columnSpacing: 22,
                  headingTextStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: Sky.ink,
                  ),
                  columns: [
                    for (var i = 0; i < s.headers.length; i++)
                      DataColumn(label: Text(s.headers[i]), numeric: i > 0),
                  ],
                  rows: [
                    for (final row in s.rows)
                      DataRow(
                        cells: [
                          for (final cell in row)
                            DataCell(
                              Text(cell, style: const TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (r.memberReceived.isEmpty &&
          r.choirReceived.isEmpty &&
          r.memberContributions.isEmpty &&
          r.choirContributions.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(child: Text(context.tr('trNothing'))),
        ),
    ];
  }
}
