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
