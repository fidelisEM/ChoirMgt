import 'package:intl/intl.dart';

import 'month_labels.dart';
import 'treasurer_report_sheet.dart';

String _n(double v) => NumberFormat('#,##0.##').format(v);

/// A membership report's figures as tables, for the on-screen table and for
/// export. [balance] is this currency's due/paid/outstanding from
/// `ContributionService.balanceTotalsByCurrency` (never the stale, currency-
/// less `choir_members.outstanding_fees` column); it is null when the choir
/// has no contributions in this currency.
List<ReportSection> membershipReportSections({
  required int totalMembers,
  required int activeMembers,
  required int inactiveMembers,
  required int suspendedMembers,
  required Map<String, int> growthByMonth,
  required List<Map<String, String>> members,
  required ({double due, double paid, double outstanding})? balance,
  required String currency,
  required String Function(String) t,
}) {
  final months = growthByMonth.keys.toList()..sort();
  return [
    ReportSection(
      title: t('frSummary'),
      headers: [t('cbItem'), t('amount')],
      rows: [
        [t('totalMembers'), '$totalMembers'],
        [t('active'), '$activeMembers'],
        [t('inactive'), '$inactiveMembers'],
        [t('reportSuspendedFilter'), '$suspendedMembers'],
        if (balance != null) [t('trAsked'), _n(balance.due)],
        if (balance != null) [t('frCompleted'), _n(balance.paid)],
        if (balance != null) [t('ctOutstanding'), _n(balance.outstanding)],
      ],
    ),
    if (months.isNotEmpty)
      ReportSection(
        title: t('mrGrowth'),
        headers: [t('date'), t('mrNewMembers')],
        rows: [
          for (final m in months) [monthLabel(m), '${growthByMonth[m] ?? 0}'],
        ],
      ),
    if (members.isNotEmpty)
      ReportSection(
        title: t('members'),
        headers: [
          t('ysMember'),
          t('memberIdLabel'),
          t('status'),
          t('mrJoined'),
        ],
        rows: [
          for (final m in members)
            [
              m['name'] ?? '',
              m['registration'] ?? '',
              m['status'] ?? '',
              m['joined'] ?? '',
            ],
        ],
      ),
  ];
}
