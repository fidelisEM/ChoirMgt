import 'package:intl/intl.dart';

import '../models/year_statement_model.dart';
import 'treasurer_report_sheet.dart';

String _n(double v) => NumberFormat('#,##0.##').format(v);
String _d(DateTime? d) => d == null ? '' : DateFormat('d MMM y').format(d);

/// The statement as tables, one block of tables for each currency (nothing is
/// added across currencies): a summary, the contributions, the payments with
/// their receipt numbers and the reversed payments. [t] gives the words in the
/// person's language.
List<ReportSection> yearStatementSections(
  YearStatement s,
  String Function(String) t,
) {
  final out = <ReportSection>[];
  for (final tot in s.totals) {
    final c = tot.currency;
    final contributions = s.obligations.where((o) => o.currency == c).toList();
    final payments = s.payments.where((p) => p.currency == c).toList();
    final reversed = s.reversed.where((r) => r.currency == c).toList();

    out.add(
      ReportSection(
        title: '$c · ${t('ysSummary')}',
        headers: [t('cbItem'), t('amount')],
        rows: [
          [t('ysAsked'), _n(tot.asked)],
          [t('ysPaidTowards'), _n(tot.paidInYear)],
          [t('ysOutstanding'), _n(tot.outstanding)],
          [t('ysReceived'), _n(tot.received)],
          [t('ysCounted'), _n(tot.counted)],
          [t('trNotCounted'), _n(tot.notCounted)],
          if (tot.reversed > 0) [t('trReversed'), _n(tot.reversed)],
        ],
      ),
    );
    if (contributions.isNotEmpty) {
      out.add(
        ReportSection(
          title: '$c · ${t('ysContributions')}',
          headers: [
            t('ctContribution'),
            t('ysDue'),
            t('trAsked'),
            t('ysPaidInYear'),
            t('ysPaidToEnd'),
            t('ysOutstanding'),
          ],
          rows: [
            for (final o in contributions)
              [
                o.title,
                _d(o.dueDate),
                _n(o.asked),
                _n(o.paidInYear),
                _n(o.paidToEnd),
                o.status == 'active' ? _n(o.outstanding) : t('ysClosed'),
              ],
          ],
        ),
      );
    }
    if (payments.isNotEmpty) {
      out.add(
        ReportSection(
          title: '$c · ${t('ysPayments')}',
          headers: [
            t('date'),
            t('ysReceiptNo'),
            t('ctReference'),
            t('amount'),
            t('ysCounted'),
          ],
          rows: [
            for (final p in payments)
              [
                _d(p.date),
                p.receiptNo.isEmpty ? t('ysNoReceipt') : p.receiptNo,
                p.reference,
                _n(p.amount),
                _n(p.counted),
              ],
          ],
        ),
      );
    }
    if (reversed.isNotEmpty) {
      out.add(
        ReportSection(
          title: '$c · ${t('trReversed')}',
          headers: [t('date'), t('ctReference'), t('amount'), t('ysReason')],
          rows: [
            for (final r in reversed)
              [_d(r.date), r.reference, _n(r.amount), r.reason],
          ],
        ),
      );
    }
  }
  return out;
}
