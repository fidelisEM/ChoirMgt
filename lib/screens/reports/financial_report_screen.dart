import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/financial_report_model.dart';
import '../../models/models.dart';
import '../../services/report_service.dart';
import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/financial_report_sheet.dart';
import '../../utils/member_summaries.dart';
import '../../utils/month_labels.dart';
import '../../utils/report_period.dart';
import '../../widgets/page_column.dart';
import '../../widgets/report_ui.dart';

/// How a choir's money looks for a period: what was recorded, by status, by
/// contribution type, by method and by month, who paid the most, and what is
/// still owed — all for one currency at a time, never two added together.
class FinancialReportScreen extends StatefulWidget {
  const FinancialReportScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<FinancialReportScreen> createState() => _FinancialReportScreenState();
}

class _FinancialReportScreenState extends State<FinancialReportScreen> {
  final _service = ReportService();
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _custom;
  Map<String, CurrencyFinancials> _byCurrency = {};
  List<Map<String, dynamic>> _payments = [];
  String _currency = 'TZS';
  String? _typeFilter;
  String? _methodFilter;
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
    final report = await _service.generateFinancialReport(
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
    final byCurrency =
        (report['by_currency'] as Map<String, CurrencyFinancials>?) ?? {};
    setState(() {
      _loading = false;
      _byCurrency = byCurrency;
      _payments = List<Map<String, dynamic>>.from(
        report['payments'] as List? ?? const [],
      );
      _typeFilter = null;
      _methodFilter = null;
      if (!byCurrency.containsKey(_currency)) {
        _currency = byCurrency.keys.isEmpty ? 'TZS' : byCurrency.keys.first;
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

  CurrencyFinancials? get _current => _byCurrency[_currency];

  Future<void> _export(String kind) async {
    final f = _current;
    if (f == null) return;
    final sections = financialReportSections(f, context.tr);
    final title =
        '${context.tr('reportFinancialReportTitle')}: ${widget.choir.name}';
    final saved = await saveSections(
      kind: kind,
      fileName:
          'financial_report_${DateFormat('yyyyMMdd').format(_range.from)}_$_currency',
      title: title,
      subtitle: '$_periodText · $_currency',
      period: _periodText,
      currency: _currency,
      sections: sections,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: saved == null ? Colors.red : Colors.green,
        content: Text(
          saved == null
              ? context.tr('ctExportFailed')
              : context.tr('ctExported'),
        ),
      ),
    );
  }

  List<RChartItem> _typeItems(CurrencyFinancials f) => [
    for (final e in f.byType.entries)
      RChartItem(
        key: e.key,
        label: _typeLabel(e.key),
        value: e.value,
        valueLabel: formatMoney(e.value, _currency),
      ),
  ];

  String _typeLabel(String type) => switch (type) {
    'monthly' => context.tr('portalTypeMonthly'),
    'registration' => context.tr('portalTypeRegistration'),
    'quarterly' => context.tr('portalTypeQuarterly'),
    'annual' => context.tr('portalTypeAnnual'),
    'special' => context.tr('portalTypeSpecial'),
    _ => context.tr('portalTypeOther'),
  };

  List<RChartItem> _methodItems(CurrencyFinancials f) => [
    for (final e in f.byMethod.entries)
      RChartItem(
        key: e.key,
        label: context.tr('ctMethod_${e.key}'),
        value: e.value,
        valueLabel: formatMoney(e.value, _currency),
      ),
  ];

  List<RChartItem> _monthItems(CurrencyFinancials f) {
    final months = f.byMonth.keys.toList()..sort();
    return [
      for (final m in months)
        RChartItem(
          label: monthLabel(m),
          value: f.byMonth[m] ?? 0,
          valueLabel: formatMoney(f.byMonth[m] ?? 0, _currency),
        ),
    ];
  }

  List<RChartItem> _payerItems(CurrencyFinancials f) => [
    for (final p in f.topPayers)
      RChartItem(
        label: p.name.isEmpty ? context.tr('reportUnknownFallback') : p.name,
        value: p.amount,
        valueLabel: formatMoney(p.amount, _currency),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final f = _current;
    return Scaffold(
      backgroundColor: RColors.bg,
      appBar: AppBar(
        title: Text(context.tr('reportFinancialReportTitle')),
        backgroundColor: RColors.navy,
        foregroundColor: Colors.white,
        actions: [
          if (f != null)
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
              else if (f == null || _byCurrency.isEmpty)
                REmptyState(message: context.tr('reportNoPaymentDataFound'))
              else
                ..._content(f),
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
        if (_byCurrency.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final c in _byCurrency.keys)
                RChip(
                  label: c,
                  selected: _currency == c,
                  onTap: () => setState(() {
                    _currency = c;
                    _typeFilter = null;
                    _methodFilter = null;
                  }),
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

  List<Widget> _content(CurrencyFinancials f) {
    final typeKnown = f.byType.keys.toList();
    final methodKnown = f.byMethod.keys.toList();
    final payments = _filteredPayments();

    return [
      RCard(
        gradient: RColors.hero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RStat(
              label: context.tr('frCompleted'),
              value: formatMoney(f.completedAmount, _currency),
              big: true,
              onSurfaceDark: true,
            ),
            const SizedBox(height: 14),
            RStatRow(
              stats: [
                RStat(
                  label: context.tr('frPending'),
                  value: formatMoney(f.pendingAmount, _currency),
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('frRefunded'),
                  value: formatMoney(f.refundedAmount, _currency),
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('ctOutstanding'),
                  value: formatMoney(f.totalOutstanding, _currency),
                  onSurfaceDark: true,
                ),
                RStat(
                  label: context.tr('trCollected'),
                  value: '${f.collectionRate.round()}%',
                  onSurfaceDark: true,
                ),
              ],
            ),
          ],
        ),
      ),
      if (f.byType.isNotEmpty)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('frByType'),
                icon: Icons.category_outlined,
              ),
              RBarChart(
                items: _typeItems(f),
                colorOf: (i) => categoryColor(i.key ?? i.label, typeKnown),
                onTapItem: (i) => setState(
                  () => _typeFilter = _typeFilter == i.key ? null : i.key,
                ),
              ),
            ],
          ),
        ),
      if (f.byMethod.isNotEmpty)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('ctMethod'),
                icon: Icons.payments_outlined,
              ),
              RBarChart(
                items: _methodItems(f),
                colorOf: (i) => categoryColor(i.key ?? i.label, methodKnown),
                onTapItem: (i) => setState(
                  () => _methodFilter = _methodFilter == i.key ? null : i.key,
                ),
              ),
            ],
          ),
        ),
      if (f.byMonth.length > 1)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('frByMonth'),
                icon: Icons.show_chart,
              ),
              RBarChart(items: _monthItems(f)),
            ],
          ),
        ),
      if (f.topPayers.isNotEmpty)
        RCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RSectionTitle(
                title: context.tr('frTopPayers'),
                icon: Icons.emoji_events_outlined,
              ),
              RBarChart(items: _payerItems(f), colorOf: (_) => RColors.gold),
            ],
          ),
        ),
      RCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RSectionTitle(
              title: context.tr('reportRecentPaymentsTitle'),
              icon: Icons.receipt_long_outlined,
              trailing: (_typeFilter != null || _methodFilter != null)
                  ? TextButton(
                      onPressed: () => setState(() {
                        _typeFilter = null;
                        _methodFilter = null;
                      }),
                      child: Text(context.tr('reportClearFilter')),
                    )
                  : null,
            ),
            RDataTable(
              headers: [
                context.tr('date'),
                context.tr('ysMember'),
                context.tr('amount'),
                context.tr('status'),
              ],
              numericColumns: const {2},
              rows: payments,
              emptyMessage: context.tr('reportNoPaymentDataFound'),
            ),
          ],
        ),
      ),
    ];
  }

  String _statusLabel(String status) => switch (status) {
    'completed' => context.tr('portalStatusPaid'),
    'pending' => context.tr('portalPending'),
    'refunded' => context.tr('portalStatusRefunded'),
    _ => context.tr('portalStatusFailed'),
  };

  List<List<String>> _filteredPayments() {
    final rows = _payments.where((p) {
      final currency = ((p['currency'] as String?) ?? '').isEmpty
          ? 'TZS'
          : p['currency'] as String;
      if (currency != _currency) return false;
      if (_typeFilter != null && p['type'] != _typeFilter) return false;
      if (_methodFilter != null && p['method'] != _methodFilter) return false;
      return true;
    }).toList();

    final fmt = DateFormat('d MMM y');
    return [
      for (final p in rows)
        [
          fmt.format(
            DateTime.tryParse('${p['payment_date'] ?? ''}') ?? DateTime.now(),
          ),
          '${(p['choir_members'] as Map?)?['users']?['full_name'] ?? ''}',
          formatMoney(((p['amount'] ?? 0) as num).toDouble(), _currency),
          _statusLabel('${p['status'] ?? ''}'),
        ],
    ];
  }
}
