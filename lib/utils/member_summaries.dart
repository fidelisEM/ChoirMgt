import 'package:intl/intl.dart';

/// Counts and rate from a member's own attendance rows.
class AttendanceSummary {
  const AttendanceSummary({
    required this.present,
    required this.late,
    required this.absent,
    this.excused = 0,
  });

  factory AttendanceSummary.fromRows(List<Map<String, dynamic>> rows) {
    var present = 0, late = 0, absent = 0, excused = 0;
    for (final row in rows) {
      switch (row['status']) {
        case 'present':
          present++;
        case 'late':
          late++;
        case 'excused':
          excused++;
        default:
          absent++;
      }
    }
    return AttendanceSummary(
      present: present,
      late: late,
      absent: absent,
      excused: excused,
    );
  }

  final int present;
  final int late;
  final int absent;
  final int excused;

  int get total => present + late + absent + excused;

  /// Share of events attended (present or late), 0 to 100.
  double get rate => total == 0 ? 0 : (present + late) / total * 100;
}

/// Totals from a member's own payment rows.
class ContributionSummary {
  const ContributionSummary({
    required this.totalPaid,
    required this.pending,
    required this.byType,
    required this.currency,
  });

  factory ContributionSummary.fromRows(List<Map<String, dynamic>> rows) {
    var paid = 0.0, pending = 0.0;
    final byType = <String, double>{};
    var currency = '';
    for (final row in rows) {
      final amount = (row['amount'] as num?)?.toDouble() ?? 0;
      if (currency.isEmpty) currency = (row['currency'] ?? '') as String;
      switch (row['status']) {
        case 'completed':
          paid += amount;
          final type = (row['type'] ?? 'other') as String;
          byType[type] = (byType[type] ?? 0) + amount;
        case 'pending':
          pending += amount;
      }
    }
    return ContributionSummary(
      totalPaid: paid,
      pending: pending,
      byType: byType,
      currency: currency.isEmpty ? 'TZS' : currency,
    );
  }

  /// Completed payments only.
  final double totalPaid;
  final double pending;

  /// Completed payments by type (monthly, registration, special...).
  final Map<String, double> byType;
  final String currency;
}

String formatMoney(double amount, String currency) =>
    '$currency ${NumberFormat('#,##0').format(amount.round())}';
