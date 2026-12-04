import '../models/financial_report_model.dart';

/// Groups a choir's payments by currency and attaches what is still owed in
/// each. Pure and currency-correct: nothing here ever adds two currencies'
/// amounts together, which is the one thing a financial report must never
/// do. [payments] are rows as Supabase returns them from the `payments`
/// table (joined to `choir_members.users` for the payer's name); [balances]
/// is what [report] still owes per currency (from
/// `ContributionService.balanceTotalsByCurrency`, the same figures the
/// Treasurer Report uses).
Map<String, CurrencyFinancials> financialsByCurrency(
  List<Map<String, dynamic>> payments,
  Map<String, ({double due, double paid, double outstanding})> balances, {
  int topPayersLimit = 10,
}) {
  final totals = <String, double>{};
  final completed = <String, double>{};
  final pending = <String, double>{};
  final refunded = <String, double>{};
  final byType = <String, Map<String, double>>{};
  final byMethod = <String, Map<String, double>>{};
  final byMonth = <String, Map<String, double>>{};
  final payers = <String, Map<String, ({String name, double amount})>>{};

  String currencyOf(Map<String, dynamic> p) {
    final c = p['currency'] as String?;
    return (c == null || c.isEmpty) ? 'TZS' : c;
  }

  final currencies = <String>{...balances.keys};
  for (final p in payments) {
    currencies.add(currencyOf(p));
  }

  for (final currency in currencies) {
    totals[currency] = 0;
    completed[currency] = 0;
    pending[currency] = 0;
    refunded[currency] = 0;
    byType[currency] = {};
    byMethod[currency] = {};
    byMonth[currency] = {};
    payers[currency] = {};
  }

  for (final payment in payments) {
    final currency = currencyOf(payment);
    final amount = ((payment['amount'] ?? 0) as num).toDouble();
    final status = (payment['status'] as String?) ?? '';

    // A failed, cancelled or reversed payment is not money: it is left out
    // of every total, so it cannot inflate what was "recorded".
    if (status != 'completed' && status != 'pending' && status != 'refunded') {
      continue;
    }
    totals[currency] = (totals[currency] ?? 0) + amount;
    switch (status) {
      case 'completed':
        completed[currency] = (completed[currency] ?? 0) + amount;
      case 'pending':
        pending[currency] = (pending[currency] ?? 0) + amount;
      case 'refunded':
        refunded[currency] = (refunded[currency] ?? 0) + amount;
    }

    final type = (payment['type'] as String?) ?? 'other';
    final typeMap = byType[currency]!;
    typeMap[type] = (typeMap[type] ?? 0) + amount;

    final method = (payment['method'] as String?) ?? 'other';
    final methodMap = byMethod[currency]!;
    methodMap[method] = (methodMap[method] ?? 0) + amount;

    final paymentDate = DateTime.tryParse('${payment['payment_date'] ?? ''}');
    if (paymentDate != null) {
      final monthKey =
          '${paymentDate.year}-${paymentDate.month.toString().padLeft(2, '0')}';
      final monthMap = byMonth[currency]!;
      monthMap[monthKey] = (monthMap[monthKey] ?? 0) + amount;
    }

    if (status == 'completed') {
      final memberId = '${payment['member_id']}';
      final memberData = payment['choir_members'] as Map?;
      final userData = memberData?['users'] as Map?;
      final name =
          (userData?['full_name'] as String?) ??
          (memberData?['registration_number'] as String?) ??
          '';
      final map = payers[currency]!;
      final existing = map[memberId];
      map[memberId] = (
        name: name.isEmpty ? (existing?.name ?? '') : name,
        amount: (existing?.amount ?? 0) + amount,
      );
    }
  }

  return {
    for (final currency in currencies)
      currency: CurrencyFinancials(
        currency: currency,
        totalAmount: totals[currency] ?? 0,
        completedAmount: completed[currency] ?? 0,
        pendingAmount: pending[currency] ?? 0,
        refundedAmount: refunded[currency] ?? 0,
        totalOutstanding: balances[currency]?.outstanding ?? 0,
        due: balances[currency]?.due ?? 0,
        paid: balances[currency]?.paid ?? 0,
        byType: byType[currency] ?? const {},
        byMethod: byMethod[currency] ?? const {},
        byMonth: byMonth[currency] ?? const {},
        topPayers:
            ((payers[currency]?.values.toList() ?? const [])
                  ..sort((a, b) => b.amount.compareTo(a.amount)))
                .where((p) => p.name.isNotEmpty || p.amount > 0)
                .take(topPayersLimit)
                .map((p) => PayerAmount(name: p.name, amount: p.amount))
                .toList(),
      ),
  };
}
