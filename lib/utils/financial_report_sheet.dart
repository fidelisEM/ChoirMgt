import 'package:intl/intl.dart';

import '../models/financial_report_model.dart';
import 'month_labels.dart';
import 'payment_labels.dart';
import 'treasurer_report_sheet.dart';

String _n(double v) => NumberFormat('#,##0.##').format(v);

/// One currency's financial report as tables, for the on-screen detail table
/// and for its PDF/Excel/CSV export (so the two always agree). [t] gives the
/// words in the person's language.
List<ReportSection> financialReportSections(
  CurrencyFinancials f,
  String Function(String) t,
) {
  final months = f.byMonth.keys.toList()..sort();
  return [
    ReportSection(
      title: t('frSummary'),
      headers: [t('cbItem'), t('amount')],
      rows: [
        [t('frTotalRecorded'), _n(f.totalAmount)],
        [t('frCompleted'), _n(f.completedAmount)],
        [t('frPending'), _n(f.pendingAmount)],
        [t('frRefunded'), _n(f.refundedAmount)],
        [t('ctOutstanding'), _n(f.totalOutstanding)],
        [t('trCollected'), '${f.collectionRate.round()}%'],
      ],
    ),
    if (f.byType.isNotEmpty)
      ReportSection(
        title: t('frByType'),
        headers: [t('frType'), t('amount')],
        rows: [
          for (final e in f.byType.entries)
            [paymentTypeLabel(e.key, t), _n(e.value)],
        ],
      ),
    if (f.byMethod.isNotEmpty)
      ReportSection(
        title: t('ctMethod'),
        headers: [t('ctMethod'), t('amount')],
        rows: [
          for (final e in f.byMethod.entries)
            [t('ctMethod_${e.key}'), _n(e.value)],
        ],
      ),
    if (months.isNotEmpty)
      ReportSection(
        title: t('frByMonth'),
        headers: [t('date'), t('amount')],
        rows: [
          for (final m in months) [monthLabel(m), _n(f.byMonth[m] ?? 0)],
        ],
      ),
    if (f.topPayers.isNotEmpty)
      ReportSection(
        title: t('frTopPayers'),
        headers: [t('ysMember'), t('amount')],
        rows: [
          for (final p in f.topPayers)
            [
              p.name.isEmpty ? t('reportUnknownFallback') : p.name,
              _n(p.amount),
            ],
        ],
      ),
  ];
}
