/// A monthly contribution that creates itself (migration 069).
class ContributionSchedule {
  const ContributionSchedule({
    required this.id,
    required this.title,
    required this.amount,
    required this.currency,
    required this.dueDay,
    required this.startMonth,
    required this.lastPeriod,
    required this.active,
  });

  factory ContributionSchedule.fromJson(Map<String, dynamic> j) =>
      ContributionSchedule(
        id: '${j['id']}',
        title: '${j['title']}',
        amount: ((j['amount'] ?? 0) as num).toDouble(),
        currency: '${j['currency']}',
        dueDay: ((j['due_day'] ?? 1) as num).toInt(),
        startMonth: DateTime.parse('${j['start_month']}'),
        lastPeriod: DateTime.tryParse('${j['last_period'] ?? ''}'),
        active: j['active'] != false,
      );

  final String id;
  final String title;
  final double amount;
  final String currency;
  final int dueDay;
  final DateTime startMonth;

  /// The last month a contribution was made for; null before the first.
  final DateTime? lastPeriod;
  final bool active;
}
