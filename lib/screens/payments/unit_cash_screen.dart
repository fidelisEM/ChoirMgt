import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../models/finance_model.dart';
import '../../models/models.dart';
import '../../services/export_service.dart';
import '../../services/finance_service.dart';
import '../../services/treasurer_report_pdf.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/cash_book_sheet.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_summaries.dart';
import '../../utils/report_period.dart';
import '../../utils/spreadsheet_io.dart';
import '../../utils/treasurer_report_sheet.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'cash_book_screen.dart';
import 'create_contribution_screen.dart' show scopeLevelLabel;

/// The cash position of a parish, decania, jimbo or taifa: every choir's
/// money in the period (received from members, paid up, spent, left in hand),
/// the totals, and what the unit itself collected from choirs. It is a
/// summary, not a ledger: each choir keeps its own cash book and its own
/// closing.
class UnitCashScreen extends StatefulWidget {
  const UnitCashScreen({
    super.key,
    required this.choir,
    required this.levels,
    this.initialLevel,
  });

  final ChoirModel choir;

  /// The wider levels the person is Treasurer of.
  final List<String> levels;
  final String? initialLevel;

  @override
  State<UnitCashScreen> createState() => _UnitCashScreenState();
}

class _UnitCashScreenState extends State<UnitCashScreen> {
  final _service = FinanceService();
  late String _level =
      widget.initialLevel != null && widget.levels.contains(widget.initialLevel)
      ? widget.initialLevel!
      : widget.levels.first;
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _custom;
  String _currency = CurrencyUtils.getDefaultCurrency();
  UnitCashSummary? _summary;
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
    final result = await _service.unitCash(
      anchorChoir: widget.choir.id,
      level: _level,
      currency: _currency,
      from: r.from,
      to: r.to,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _summary = result.summary;
      _error = result.error;
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _custom,
    );
    if (picked == null) return;
    setState(() {
      _custom = picked;
      _period = ReportPeriod.custom;
    });
    await _load();
  }

  Future<void> _export(UnitCashSummary u, String kind) async {
    final sections = unitCashSections(u, context.tr);
    final title =
        '${context.tr('ucTitle')}: ${scopeLevelLabel(context, _level)}';
    final stacked = stackedSheet(
      title: '$title · ${widget.choir.name}',
      period: _periodText,
      currency: _currency,
      sections: sections,
    );
    final name =
        'unit_cash_${_level}_${DateFormat('yyyyMMdd').format(_range.from)}_$_currency';
    final export = ExportService();
    String? saved;
    if (kind == 'pdf') {
      saved = await export.saveBytes(
        await buildTreasurerReportPdf(
          title: title,
          subtitle: '${widget.choir.name} · $_periodText · $_currency',
          sections: sections,
          generated: DateFormat('d MMM y HH:mm').format(DateTime.now()),
        ),
        '$name.pdf',
      );
    } else if (kind == 'xlsx') {
      saved = await export.saveBytes(
        encodeXlsx(context.tr('ucTitle'), stacked.rows),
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
    final u = _summary;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('ucTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        actions: [
          if (u != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              onSelected: (v) => _export(u, v),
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
              _controls(),
              const SizedBox(height: 10),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(color: Sky.strong),
                  ),
                )
              else if (_error != null)
                SkyCard(accent: AppColors.error, child: Text(_error!))
              else if (u != null)
                ..._content(u),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls() => Column(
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
      const SizedBox(height: 10),
      Row(
        children: [
          Text(
            '${context.tr('payCurrencyLabel')}: ',
            style: const TextStyle(color: Sky.mute),
          ),
          DropdownButton<String>(
            value: _currency,
            underline: const SizedBox.shrink(),
            items: [
              for (final c in CurrencyUtils.getSupportedCurrencies())
                DropdownMenuItem(value: c, child: Text(c)),
            ],
            onChanged: (v) {
              setState(() => _currency = v ?? _currency);
              _load();
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _periodText,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Sky.mute),
            ),
          ),
        ],
      ),
    ],
  );

  List<Widget> _content(UnitCashSummary u) {
    final fmt = DateFormat('d MMM');
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w800, color: Sky.ink),
      ),
    );
    return [
      SkyCard(
        gradient: Sky.hero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkyStat(
              label: context.tr('ucHeld'),
              value: formatMoney(u.held, u.currency),
              big: true,
            ),
            const SizedBox(height: 10),
            SkyStatRow(
              stats: [
                SkyStat(
                  label: context.tr('ucReceived'),
                  value: formatMoney(u.received, u.currency),
                  color: AppColors.success,
                ),
                SkyStat(
                  label: context.tr('ucRemitted'),
                  value: formatMoney(u.remitted, u.currency),
                ),
                SkyStat(
                  label: context.tr('trSpent'),
                  value: formatMoney(u.spent, u.currency),
                  color: AppColors.error,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('ucNote'),
              style: const TextStyle(fontSize: 11, color: Sky.mute),
            ),
          ],
        ),
      ),
      SkyCard(
        accent: Sky.strong,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${context.tr('ucUnitBook')}: ${scopeLevelLabel(context, _level)}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
            const SizedBox(height: 8),
            SkyStatRow(
              stats: [
                SkyStat(
                  label: context.tr('ucCollected'),
                  value: formatMoney(u.collectedTotal, u.currency),
                  color: AppColors.success,
                ),
                SkyStat(
                  label: context.tr('ucUnitSpent'),
                  value: formatMoney(u.unitSpent, u.currency),
                  color: AppColors.error,
                ),
                if (u.unitBalance != null)
                  SkyStat(
                    label: context.tr('cbClosingBalance'),
                    value: formatMoney(u.unitBalance!, u.currency),
                    big: true,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                await Get.to(
                  () => CashBookScreen(choir: widget.choir, level: _level),
                );
                if (mounted) _load();
              },
              icon: const Icon(Icons.menu_book_outlined, size: 18),
              label: Text(context.tr('ucOpenBook')),
            ),
          ],
        ),
      ),
      if (u.choirs.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(child: Text(context.tr('cbNothing'))),
        )
      else ...[
        heading(context.tr('ucByChoir')),
        for (final c in u.choirs)
          SkyCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.choir,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Sky.ink,
                        ),
                      ),
                    ),
                    Text(
                      formatMoney(c.held, u.currency),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${context.tr('ucReceived')}: ${formatMoney(c.received, u.currency)}'
                  '  ·  ${context.tr('ucRemitted')}: ${formatMoney(c.remitted, u.currency)}'
                  '  ·  ${context.tr('trSpent')}: ${formatMoney(c.spent, u.currency)}',
                  style: const TextStyle(fontSize: 12, color: Sky.mute),
                ),
              ],
            ),
          ),
      ],
      if (u.collected.isNotEmpty) ...[
        heading(context.tr('ucCollectedLines')),
        for (final c in u.collected)
          SkyCard(
            accent: AppColors.success,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.choir,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${fmt.format(c.date)} · ${c.title}${c.reference.isEmpty ? '' : ' · ${c.reference}'}',
                        style: const TextStyle(fontSize: 12, color: Sky.mute),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '+${formatMoney(c.amount, u.currency)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.success,
                      ),
                    ),
                    Text(
                      formatMoney(c.running, u.currency),
                      style: const TextStyle(fontSize: 11, color: Sky.mute),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    ];
  }
}
