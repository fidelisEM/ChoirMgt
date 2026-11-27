import 'package:intl/intl.dart';

import '../models/finance_model.dart';
import '../models/treasurer_report_model.dart';

/// One table of the report, used for the screen's exports.
class ReportSection {
  const ReportSection({
    required this.title,
    required this.headers,
    required this.rows,
  });

  final String title;
  final List<String> headers;
  final List<List<String>> rows;
}

String _n(double v) => NumberFormat('#,##0.##').format(v);

/// The report as tables, for [currency] only, so nothing is added across
/// currencies. [t] gives the words in the person's language. Sections with
/// nothing in them are left out.
List<ReportSection> reportSections(
  TreasurerReport r,
  String currency,
  String Function(String) t, {
  ExpenseTotals? spent,
}) {
  bool mine(String c) => c == currency;
  final sections = <ReportSection>[];
  void add(String title, List<String> headers, List<List<String>> rows) {
    if (rows.isNotEmpty) {
      sections.add(ReportSection(title: title, headers: headers, rows: rows));
    }
  }

  final received = [
    for (final x in r.memberReceived)
      if (mine(x.currency))
        [
          t('trFromMembers'),
          '${x.payments}',
          _n(x.received),
          _n(x.counted),
          _n(x.notCounted),
        ],
    for (final x in r.choirReceived)
      if (mine(x.currency))
        [
          t('trFromChoirs'),
          '${x.payments}',
          _n(x.received),
          _n(x.counted),
          _n(x.notCounted),
        ],
  ];
  add(t('trReceived'), [
    t('trSource'),
    t('trPayments'),
    t('trReceivedAmount'),
    t('trCounted'),
    t('trNotCounted'),
  ], received);

  if (spent != null) {
    final out = spent.byCurrency[currency] ?? 0;
    final received = r.memberReceived
        .where((x) => mine(x.currency))
        .fold<double>(0, (s, x) => s + x.received);
    add(
      t('trMoneyOut'),
      [t('cbItem'), t('amount')],
      [
        if (out > 0 || received > 0) [t('trReceivedFromMembers'), _n(received)],
        if (out > 0) [t('trSpent'), _n(out)],
        if (out > 0 || received > 0) [t('trNet'), _n(received - out)],
        for (final c in spent.byCategory)
          if (mine(c.currency)) ['  ${t('exCat_${c.category}')}', _n(c.amount)],
      ],
    );
  }

  add(
    t('trByMonth'),
    [t('trMonth'), t('amount')],
    [
      for (final x in r.memberByMonth)
        if (mine(x.currency)) [x.label, _n(x.amount)],
    ],
  );
  add(
    t('trByMethod'),
    [t('ctMethod'), t('trPayments'), t('amount')],
    [
      for (final x in r.memberByMethod)
        if (mine(x.currency))
          [t('ctMethod_${x.label}'), '${x.payments}', _n(x.amount)],
    ],
  );
  add(
    t('trByChoir'),
    [t('choirLabel'), t('trPayments'), t('amount')],
    [
      for (final x in r.memberByChoir)
        if (mine(x.currency)) [x.label, '${x.payments}', _n(x.amount)],
      for (final x in r.choirByChoir)
        if (mine(x.currency))
          ['${x.label} (${t('trFromChoirs')})', '${x.payments}', _n(x.amount)],
    ],
  );

  List<List<String>> contributionRows(List<ContributionLine> list) => [
    for (final c in list)
      if (mine(c.currency))
        [
          c.title,
          '${c.parties}',
          '${c.unpaid}',
          _n(c.due),
          _n(c.paid),
          _n(c.outstanding),
          '${(c.share * 100).round()}%',
        ],
  ];
  final heads = [
    t('trContribution'),
    t('trAsked'),
    t('trNotPaid'),
    t('ctTotalDue'),
    t('ctTotalPaid'),
    t('ctOutstanding'),
    t('trCollected'),
  ];
  add(
    t('trMemberContributions'),
    heads,
    contributionRows(r.memberContributions),
  );
  add(t('trChoirContributions'), heads, contributionRows(r.choirContributions));

  add(
    t('trMembersOwing'),
    [t('name'), t('choirLabel'), t('ctOutstanding')],
    [
      for (final x in r.membersOwing)
        if (mine(x.currency)) [x.name, x.choir, _n(x.outstanding)],
    ],
  );
  add(
    t('trChoirsOwing'),
    [t('choirLabel'), t('ctOutstanding')],
    [
      for (final x in r.choirsOwing)
        if (mine(x.currency)) [x.name, _n(x.outstanding)],
    ],
  );
  add(
    t('trReversed'),
    [t('trSource'), t('trPayments'), t('amount')],
    [
      for (final x in r.memberReversed)
        if (mine(x.currency))
          [t('trFromMembers'), '${x.payments}', _n(x.amount)],
      for (final x in r.choirReversed)
        if (mine(x.currency))
          [t('trFromChoirs'), '${x.payments}', _n(x.amount)],
    ],
  );
  add(
    t('trToReview'),
    [t('trPayments'), t('amount')],
    [
      for (final x in r.review)
        if (mine(x.currency)) ['${x.payments}', _n(x.amount)],
    ],
  );
  return sections;
}

/// The sections stacked into one sheet: a title, the period, then each table
/// under its heading. [headerRows] lists the rows that are table headings.
({List<List<String>> rows, List<int> headerRows}) stackedSheet({
  required String title,
  required String period,
  required String currency,
  required List<ReportSection> sections,
}) {
  final rows = <List<String>>[
    [title],
    [period, currency],
    [],
  ];
  final headerRows = <int>[];
  for (final s in sections) {
    rows.add([s.title]);
    headerRows.add(rows.length);
    rows.add(s.headers);
    rows.addAll(s.rows);
    rows.add([]);
  }
  return (rows: rows, headerRows: headerRows);
}
