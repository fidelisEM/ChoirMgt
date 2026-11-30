/// One member's (or choir's) completed payments in one currency, for a
/// ranked "who paid the most" list.
class PayerAmount {
  const PayerAmount({required this.name, required this.amount});

  final String name;
  final double amount;
}

/// A choir's payments and what its members still owe, for one currency.
/// Never mixed with another currency: a choir that has taken more than one
/// gets one of these per currency it has used.
class CurrencyFinancials {
  const CurrencyFinancials({
    required this.currency,
    required this.totalAmount,
    required this.completedAmount,
    required this.pendingAmount,
    required this.refundedAmount,
    required this.totalOutstanding,
    required this.byType,
    required this.byMethod,
    required this.byMonth,
    required this.topPayers,
  });

  final String currency;

  /// Every payment recorded, whatever its status.
  final double totalAmount;
  final double completedAmount;
  final double pendingAmount;
  final double refundedAmount;

  /// What members still owe on active contributions in this currency,
  /// worked out the same way the Treasurer Report does (from
  /// `contribution_balances`), never the old stored
  /// `choir_members.outstanding_fees` column.
  final double totalOutstanding;

  final Map<String, double> byType;
  final Map<String, double> byMethod;

  /// Keyed "YYYY-MM".
  final Map<String, double> byMonth;

  /// Who paid the most, completed payments only, highest first.
  final List<PayerAmount> topPayers;

  /// Completed as a share of everything recorded, 0 to 100.
  double get collectionRate =>
      totalAmount > 0 ? (completedAmount / totalAmount) * 100 : 0;
}
