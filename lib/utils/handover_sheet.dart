import 'package:intl/intl.dart';

import 'treasurer_report_sheet.dart';

String _n(double v) => NumberFormat('#,##0.##').format(v);
String _d(DateTime? d) => d == null ? '' : DateFormat('d MMM y').format(d);

/// Where a choir's money records stand at the moment a treasurer hands over.
class HandoverSummary {
  const HandoverSummary({
    required this.choirName,
    required this.date,
    required this.treasurers,
    required this.outstanding,
    required this.cashBalances,
    required this.lastClosed,
    required this.waitingReports,
    required this.paymentsToReview,
    required this.schedules,
    required this.paymentMethods,
  });

  final String choirName;
  final DateTime date;

  /// "Name · Position" of each member whose position is treasurer.
  final List<String> treasurers;

  /// What members still owe on active contributions, by currency.
  final Map<String, double> outstanding;

  /// What the cash book shows today, by currency.
  final Map<String, double> cashBalances;

  /// The last day closed in the cash book, in any currency; null if none.
  final DateTime? lastClosed;
  final int waitingReports;
  final int paymentsToReview;

  /// Titles of the monthly schedules that are running.
  final List<String> schedules;

  /// "M-Pesa 0755..." of the ways to pay that members see.
  final List<String> paymentMethods;
}

/// What should be cleared before handing over, as translation keys: reports
/// still waiting, payments still to review, and a cash book not closed up to
/// yesterday.
List<String> handoverAttention(HandoverSummary s) {
  final today = DateTime(s.date.year, s.date.month, s.date.day);
  final yesterday = today.subtract(const Duration(days: 1));
  final closed = s.lastClosed == null
      ? null
      : DateTime(s.lastClosed!.year, s.lastClosed!.month, s.lastClosed!.day);
  return [
    if (s.waitingReports > 0) 'hoReports',
    if (s.paymentsToReview > 0) 'hoReview',
    if (closed == null || closed.isBefore(yesterday)) 'hoCashNotClosed',
  ];
}

/// The handover sheet as tables for the PDF, Excel and CSV exports.
List<ReportSection> handoverSections(
  HandoverSummary s,
  String Function(String) t,
) {
  return [
    ReportSection(
      title: t('hoSheetTitle'),
      headers: [t('cbItem'), t('amount')],
      rows: [
        [t('choir'), s.choirName],
        [t('date'), _d(s.date)],
        [
          t('hoTreasurers'),
          s.treasurers.isEmpty ? t('hoNone') : s.treasurers.join('; '),
        ],
        [
          t('hoCashClosedTo'),
          s.lastClosed == null ? t('hoNone') : _d(s.lastClosed),
        ],
        [t('hoWaitingReports'), '${s.waitingReports}'],
        [t('hoPaymentsToReview'), '${s.paymentsToReview}'],
      ],
    ),
    if (s.cashBalances.isNotEmpty)
      ReportSection(
        title: t('hoCash'),
        headers: [t('payCurrencyLabel'), t('amount')],
        rows: [
          for (final e in s.cashBalances.entries) [e.key, _n(e.value)],
        ],
      ),
    if (s.outstanding.isNotEmpty)
      ReportSection(
        title: t('hoOwed'),
        headers: [t('payCurrencyLabel'), t('amount')],
        rows: [
          for (final e in s.outstanding.entries) [e.key, _n(e.value)],
        ],
      ),
    if (s.schedules.isNotEmpty)
      ReportSection(
        title: t('scTitleScreen'),
        headers: [t('scTitle')],
        rows: [
          for (final x in s.schedules) [x],
        ],
      ),
    if (s.paymentMethods.isNotEmpty)
      ReportSection(
        title: t('piTitle'),
        headers: [t('piTitle')],
        rows: [
          for (final x in s.paymentMethods) [x],
        ],
      ),
  ];
}
