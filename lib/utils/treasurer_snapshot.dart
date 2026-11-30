import '../models/treasurer_report_model.dart';

/// The few figures a treasurer wants on first opening the app, taken from the
/// month's report for one currency. Nothing here is added across currencies.
class TreasurerSnapshot {
  const TreasurerSnapshot({
    required this.currency,
    required this.received,
    required this.counted,
    required this.owed,
    required this.collectedShare,
    required this.reviewCount,
    required this.reviewAmount,
    required this.dueSoon,
    required this.overdue,
    required this.topOwing,
    required this.currencies,
  });

  /// The currency with the most money received this month; the first
  /// currency of the report when nothing was received; null for an empty
  /// report.
  static String? mainCurrency(TreasurerReport r) {
    String? best;
    var most = -1.0;
    for (final x in r.memberReceived) {
      if (x.received > most) {
        most = x.received;
        best = x.currency;
      }
    }
    if (best != null && most > 0) return best;
    return r.currencies.isEmpty ? null : r.currencies.first;
  }

  factory TreasurerSnapshot.from(
    TreasurerReport r,
    String currency,
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final received = r.memberReceived.where((x) => x.currency == currency);
    final all = [
      ...r.memberContributions,
      ...r.choirContributions,
    ].where((c) => c.currency == currency).toList();
    final due = all.fold<double>(0, (s, c) => s + c.due);
    final paid = all.fold<double>(0, (s, c) => s + c.paid);

    final open = all.where((c) => c.outstanding > 0 && c.dueDate != null);
    final soon =
        open
            .where(
              (c) => !c.dueDate!.isAfter(today.add(const Duration(days: 14))),
            )
            .toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    final review = r.review.where((x) => x.currency == currency);

    return TreasurerSnapshot(
      currency: currency,
      received: received.fold(0, (s, x) => s + x.received),
      counted: received.fold(0, (s, x) => s + x.counted),
      owed: all.fold(0, (s, c) => s + c.outstanding),
      collectedShare: due <= 0 ? 0 : (paid / due).clamp(0, 1).toDouble(),
      reviewCount: review.fold(0, (s, x) => s + x.payments),
      reviewAmount: review.fold(0, (s, x) => s + x.amount),
      dueSoon: soon,
      overdue: soon.where((c) => c.dueDate!.isBefore(today)).length,
      topOwing: [
        ...r.membersOwing.where((x) => x.currency == currency),
      ].take(3).toList(),
      currencies: r.currencies,
    );
  }

  final String currency;
  final double received;
  final double counted;
  final double owed;

  /// Paid as a share of what was asked, 0 to 1.
  final double collectedShare;
  final int reviewCount;
  final double reviewAmount;

  /// Contributions with something owed that fall due within 14 days or are
  /// already past due, soonest first.
  final List<ContributionLine> dueSoon;
  final int overdue;
  final List<OwingLine> topOwing;
  final List<String> currencies;

  double get notCounted => received > counted ? received - counted : 0;
}
