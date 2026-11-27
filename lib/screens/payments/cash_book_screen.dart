import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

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
import 'add_expense_screen.dart';
import 'create_contribution_screen.dart' show scopeLevelLabel;
import 'reason_dialog.dart';

/// A choir's cash book: every receipt from members, every payment to a wider
/// unit and every expense, in date order with the balance after each line.
/// The treasurer sets the opening balance once, records expenses, and closes
/// each day by counting the cash: the book's balance, the count and the
/// difference are kept, and a closed day can no longer be changed.
class CashBookScreen extends StatefulWidget {
  const CashBookScreen({super.key, required this.choir, this.level = 'choir'});

  final ChoirModel choir;

  /// 'choir' for the choir's own book, or the wider unit whose book it is.
  final String level;

  @override
  State<CashBookScreen> createState() => _CashBookScreenState();
}

class _CashBookScreenState extends State<CashBookScreen> {
  final _service = FinanceService();
  ReportPeriod _period = ReportPeriod.thisMonth;
  DateTimeRange? _custom;
  String _currency = CurrencyUtils.getDefaultCurrency();
  CashBook? _book;
  List<ExpenseRow> _expenses = [];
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
    final result = await _service.cashBook(
      choirId: widget.choir.id,
      currency: _currency,
      from: r.from,
      to: r.to,
      level: widget.level,
    );
    final expenses = await _service.expenses(
      widget.choir.id,
      from: r.from,
      to: r.to,
      level: widget.level,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _book = result.book;
      _error = result.error;
      _expenses = expenses;
    });
  }

  void _toast(String? error, String okKey) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr(okKey)),
      ),
    );
    if (error == null) _load();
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

  Future<void> _addExpense() async {
    final saved = await Get.to<bool>(
      () => AddExpenseScreen(
        choir: widget.choir,
        currency: _currency,
        level: widget.level,
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _setOpening() async {
    final amount = TextEditingController();
    var asOf = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(context.tr('cbSetOpening')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('cbOpeningHelp')),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '${context.tr('cbInHand')} ($_currency)',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(DateFormat('d MMM y').format(asOf)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: asOf,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) setLocal(() => asOf = d);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(context.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(context.tr('save')),
            ),
          ],
        ),
      ),
    );
    final value = double.tryParse(amount.text.trim());
    amount.dispose();
    if (ok != true || value == null || !mounted) return;
    final error = await _service.setOpening(
      choirId: widget.choir.id,
      currency: _currency,
      asOf: asOf,
      amount: value,
      level: widget.level,
    );
    if (mounted) _toast(error, 'cbOpeningSaved');
  }

  Future<void> _closeDay() async {
    final book = _book;
    var date = DateTime.now();
    final counted = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) {
          final expected = book?.balanceOn(date);
          return AlertDialog(
            title: Text(context.tr('cbCloseDay')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('cbCloseHelp')),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event),
                    label: Text(DateFormat('d MMM y').format(date)),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (d != null) setLocal(() => date = d);
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    expected == null
                        ? context.tr('cbPickDayInPeriod')
                        : '${context.tr('cbBookShows')}: ${formatMoney(expected, _currency)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: counted,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setLocal(() {}),
                    decoration: InputDecoration(
                      labelText: '${context.tr('cbCounted')} ($_currency)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (expected != null &&
                      double.tryParse(counted.text.trim()) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${context.tr('cbDifference')}: ${formatMoney(double.parse(counted.text.trim()) - expected, _currency)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color:
                              double.parse(counted.text.trim()) - expected == 0
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: note,
                    decoration: InputDecoration(
                      labelText: context.tr('cbNote'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(context.tr('cancel')),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(context.tr('cbClose')),
              ),
            ],
          );
        },
      ),
    );
    final value = double.tryParse(counted.text.trim());
    final text = note.text.trim();
    counted.dispose();
    note.dispose();
    if (ok != true || value == null || !mounted) return;
    final result = await _service.closeDay(
      choirId: widget.choir.id,
      currency: _currency,
      date: date,
      counted: value,
      note: text,
      level: widget.level,
    );
    if (mounted) _toast(result.error, 'cbClosed');
  }

  Future<void> _openExpense(ExpenseRow e) async {
    String? link;
    if (e.attachmentPath.isNotEmpty) {
      link = await _service.attachmentUrl(e.attachmentPath);
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              formatMoney(e.amount, e.currency),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            Text(
              '${context.tr('exCat_${e.category}')} · ${DateFormat('d MMM y').format(e.date)}',
            ),
            if (e.payee.isNotEmpty) Text(e.payee),
            if (e.description.isNotEmpty) Text(e.description),
            if (e.reference.isNotEmpty)
              Text('${context.tr('ctReference')}: ${e.reference}'),
            if (e.voided)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${context.tr('exVoided')}: ${e.voidReason}',
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                if (link != null)
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(link!),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.receipt_long),
                    label: Text(context.tr('exViewFile')),
                  ),
                if (!e.voided)
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheet);
                      final reason = await askReason(
                        context,
                        title: context.tr('exVoidTitle'),
                        message: context.tr('exVoidBody'),
                      );
                      if (reason == null || !mounted) return;
                      final error = await _service.voidExpense(e.id, reason);
                      if (mounted) _toast(error, 'exVoidedDone');
                    },
                    icon: const Icon(Icons.block, color: AppColors.error),
                    label: Text(
                      context.tr('exVoid'),
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(CashBook book, String kind) async {
    final sections = cashBookSections(book, context.tr);
    final stacked = stackedSheet(
      title: '${context.tr('cbTitle')} · ${widget.choir.name}',
      period: _periodText,
      currency: _currency,
      sections: sections,
    );
    final name =
        'cash_book_${widget.level}_${DateFormat('yyyyMMdd').format(_range.from)}_$_currency';
    final export = ExportService();
    String? saved;
    if (kind == 'pdf') {
      saved = await export.saveBytes(
        await buildTreasurerReportPdf(
          title: context.tr('cbTitle'),
          subtitle: '${widget.choir.name} · $_periodText · $_currency',
          sections: sections,
          generated: DateFormat('d MMM y HH:mm').format(DateTime.now()),
        ),
        '$name.pdf',
      );
    } else if (kind == 'xlsx') {
      saved = await export.saveBytes(
        encodeXlsx(context.tr('cbTitle'), stacked.rows),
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

  IconData _icon(String kind) => switch (kind) {
    'receipt' || 'collected' => Icons.south_west,
    'remittance' => Icons.north_east,
    _ => Icons.arrow_upward,
  };

  Color _color(String kind) => (kind == 'receipt' || kind == 'collected')
      ? AppColors.success
      : AppColors.error;

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(
          widget.level == 'choir'
              ? context.tr('cbTitle')
              : '${context.tr('cbTitle')}: ${scopeLevelLabel(context, widget.level)}',
        ),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        actions: [
          if (book != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              onSelected: (v) => _export(book, v),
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        onPressed: _addExpense,
        icon: const Icon(Icons.add),
        label: Text(context.tr('exNew')),
      ),
      body: PageColumn(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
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
              else if (book != null)
                ..._content(book),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls() => Column(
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

  List<Widget> _content(CashBook b) {
    final fmt = DateFormat('d MMM');
    return [
      SkyCard(
        gradient: Sky.hero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkyStat(
              label: context.tr('cbClosingBalance'),
              value: formatMoney(b.closingBalance, b.currency),
              big: true,
            ),
            const SizedBox(height: 10),
            SkyStatRow(
              stats: [
                SkyStat(
                  label: context.tr('cbBroughtForward'),
                  value: formatMoney(b.broughtForward, b.currency),
                ),
                SkyStat(
                  label: context.tr('cbMoneyIn'),
                  value: formatMoney(b.totalIn, b.currency),
                  color: AppColors.success,
                ),
                SkyStat(
                  label: context.tr('cbMoneyOut'),
                  value: formatMoney(b.totalOut, b.currency),
                  color: AppColors.error,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (!b.hasOpening)
                  OutlinedButton.icon(
                    onPressed: _setOpening,
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: Text(context.tr('cbSetOpening')),
                  ),
                OutlinedButton.icon(
                  onPressed: _closeDay,
                  icon: const Icon(Icons.lock_clock, size: 18),
                  label: Text(context.tr('cbCloseDay')),
                ),
              ],
            ),
            if (b.lastClosed != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${context.tr('cbClosedUpTo')} ${DateFormat('d MMM y').format(b.lastClosed!)}',
                  style: const TextStyle(fontSize: 12, color: Sky.mute),
                ),
              ),
            if (!b.hasOpening)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  context.tr('cbNoOpening'),
                  style: const TextStyle(fontSize: 12, color: Sky.mute),
                ),
              ),
          ],
        ),
      ),
      if (b.entries.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(child: Text(context.tr('cbNothing'))),
        ),
      for (final e in b.entries)
        SkyCard(
          accent: _color(e.kind),
          padding: const EdgeInsets.all(12),
          onTap: e.kind == 'expense'
              ? () {
                  final row = _expenses.where((x) => x.id == e.id).firstOrNull;
                  if (row != null) _openExpense(row);
                }
              : null,
          child: Row(
            children: [
              Icon(_icon(e.kind), color: _color(e.kind), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.title.isEmpty
                          ? context.tr('cbKind_${e.kind}')
                          : e.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Sky.ink,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${fmt.format(e.date)} · ${context.tr('cbKind_${e.kind}')}${e.reference.isEmpty ? '' : ' · ${e.reference}'}',
                      style: const TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    e.moneyIn > 0
                        ? '+${formatMoney(e.moneyIn, b.currency)}'
                        : '-${formatMoney(e.moneyOut, b.currency)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _color(e.kind),
                    ),
                  ),
                  Text(
                    formatMoney(e.balance, b.currency),
                    style: const TextStyle(fontSize: 11, color: Sky.mute),
                  ),
                ],
              ),
            ],
          ),
        ),
      if (b.closings.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(
            context.tr('cbClosedDays'),
            style: const TextStyle(fontWeight: FontWeight.w800, color: Sky.ink),
          ),
        ),
        for (final c in b.closings)
          SkyCard(
            accent: c.difference == 0 ? AppColors.success : AppColors.warning,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        DateFormat('d MMM y').format(c.date),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${context.tr('cbBookBalance')} ${formatMoney(c.bookBalance, b.currency)} · ${context.tr('cbCounted')} ${formatMoney(c.counted, b.currency)}',
                        style: const TextStyle(fontSize: 12, color: Sky.mute),
                      ),
                      if (c.note.isNotEmpty)
                        Text(c.note, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                Text(
                  '${c.difference >= 0 ? '+' : ''}${formatMoney(c.difference, b.currency)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: c.difference == 0
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                ),
              ],
            ),
          ),
      ],
    ];
  }
}
