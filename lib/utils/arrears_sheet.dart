import 'package:intl/intl.dart';

import '../models/arrears_model.dart';
import 'treasurer_report_sheet.dart';

String _n(double v) => NumberFormat('#,##0.##').format(v);
String _d(DateTime? d) => d == null ? '' : DateFormat('d MMM y').format(d);

/// The arrears report as tables for the exports: how many and how much in
/// each group, then everyone who owes, latest first. [t] gives the words in
/// the person's language.
List<ReportSection> arrearsSections(
  ArrearsReport r,
  String Function(String) t,
) {
  String bucketName(ArrearsBucket b) => t('arBucket_${b.code}');
  return [
    ReportSection(
      title: t('arSummary'),
      headers: [t('arGroup'), t('arPeople'), t('amount')],
      rows: [
        for (final b in ArrearsBucket.values)
          [bucketName(b), '${r.totalFor(b).people}', _n(r.totalFor(b).amount)],
        [t('arTotal'), '${r.totalPeople}', _n(r.totalOwed)],
      ],
    ),
    if (r.choirs.isNotEmpty)
      ReportSection(
        title: t('arChoirs'),
        headers: [
          t('choir'),
          t('arGroup'),
          t('arOldestDue'),
          t('arDaysLate'),
          t('amount'),
        ],
        rows: [
          for (final c in r.choirs)
            [
              c.name,
              bucketName(c.bucket),
              _d(c.oldestDue),
              c.daysLate > 0 ? '${c.daysLate}' : '',
              _n(c.owed),
            ],
        ],
      ),
    if (r.members.isNotEmpty)
      ReportSection(
        title: t('arrMembers'),
        headers: [
          t('ysMember'),
          t('choir'),
          t('arGroup'),
          t('arOldestDue'),
          t('arDaysLate'),
          t('amount'),
        ],
        rows: [
          for (final m in r.members)
            [
              m.name,
              m.choir,
              bucketName(m.bucket),
              _d(m.oldestDue),
              m.daysLate > 0 ? '${m.daysLate}' : '',
              _n(m.owed),
            ],
        ],
      ),
  ];
}
