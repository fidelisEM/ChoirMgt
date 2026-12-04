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
    this.due = 0,
    this.paid = 0,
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

  /// What the choir asked for on its active contributions in this currency,
  /// and how much of it has been paid: the figures the Treasurer Report uses.
  final double due;
  final double paid;

  /// Paid as a share of what was asked, 0 to 100: the one meaning of
  /// "collection rate" used everywhere (the Treasurer Report's). 0 when
  /// nothing has been asked.
  double get collectionRate => due > 0 ? (paid / due) * 100 : 0;
}
