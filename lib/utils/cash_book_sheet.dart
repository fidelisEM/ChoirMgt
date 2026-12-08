import 'package:intl/intl.dart';

import '../models/finance_model.dart';
import 'treasurer_report_sheet.dart';

String _n(double v) => NumberFormat('#,##0.##').format(v);
String _d(DateTime d) => DateFormat('d MMM y').format(d);

/// The cash book as tables for the exports: the summary, then each line with
/// its running balance, then the days closed. [t] gives the words in the
/// person's language.
List<ReportSection> cashBookSections(CashBook b, String Function(String) t) {
  String kindName(String k) => t('cbKind_$k');
  return [
    ReportSection(
      title: t('cbSummary'),
      headers: [t('cbItem'), t('amount')],
      rows: [
        [t('cbBroughtForward'), _n(b.broughtForward)],
        [t('cbMoneyIn'), _n(b.totalIn)],
        [t('cbMoneyOut'), _n(b.totalOut)],
        [t('cbClosingBalance'), _n(b.closingBalance)],
      ],
    ),
    ReportSection(
      title: t('cbEntries'),
      headers: [
        t('date'),
        t('cbType'),
        t('cbDetails'),
        t('ctReference'),
        t('cbMoneyIn'),
        t('cbMoneyOut'),
        t('cbBalance'),
      ],
      rows: [
        for (final e in b.entries)
          [
            _d(e.date),
            kindName(e.kind),
            e.title,
            e.reference,
            e.moneyIn > 0 ? _n(e.moneyIn) : '',
            e.moneyOut > 0 ? _n(e.moneyOut) : '',
            _n(e.balance),
          ],
      ],
    ),
    if (b.closings.isNotEmpty)
      ReportSection(
        title: t('cbClosedDays'),
        headers: [
          t('date'),
          t('cbBookBalance'),
          t('cbCounted'),
          t('cbDifference'),
          t('cbNote'),
        ],
        rows: [
          for (final c in b.closings)
            [
              _d(c.date),
              _n(c.bookBalance),
              _n(c.counted),
              _n(c.difference),
              c.note,
            ],
        ],
      ),
  ];
}

/// A wider unit's cash position as tables for the exports.
List<ReportSection> unitCashSections(
  UnitCashSummary u,
  String Function(String) t,
) {
  return [
    ReportSection(
      title: t('ucTotals'),
      headers: [t('cbItem'), t('amount')],
      rows: [
        [t('ucReceived'), _n(u.received)],
        [t('ucRemitted'), _n(u.remitted)],
        [t('trSpent'), _n(u.spent)],
        [t('ucHeld'), _n(u.held)],
        [t('ucCollected'), _n(u.collectedTotal)],
        [t('ucUnitSpent'), _n(u.unitSpent)],
        if (u.unitBalance != null) [t('ucUnitBalance'), _n(u.unitBalance!)],
      ],
    ),
    ReportSection(
      title: t('ucByChoir'),
      headers: [
        t('choir'),
        t('ucReceived'),
        t('ucRemitted'),
        t('trSpent'),
        t('ucHeld'),
      ],
      rows: [
        for (final c in u.choirs)
          [c.choir, _n(c.received), _n(c.remitted), _n(c.spent), _n(c.held)],
      ],
    ),
    if (u.collected.isNotEmpty)
      ReportSection(
        title: t('ucCollectedLines'),
        headers: [
          t('date'),
          t('choir'),
          t('ctContribution'),
          t('ctReference'),
          t('amount'),
          t('cbBalance'),
        ],
        rows: [
          for (final c in u.collected)
            [
              _d(c.date),
              c.choir,
              c.title,
              c.reference,
              _n(c.amount),
              _n(c.running),
            ],
        ],
      ),
  ];
}
