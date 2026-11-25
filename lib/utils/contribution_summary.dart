import '../models/contribution_model.dart';

/// Due, paid and what is left, for some set of contributions.
class ContributionTotals {
  const ContributionTotals({this.due = 0, this.paid = 0});

  final double due;
  final double paid;

  /// Total due minus the payments allocated to it; never below zero.
  double get outstanding => due > paid ? due - paid : 0;

  ContributionTotals plus(ContributionBalance b) =>
      ContributionTotals(due: due + b.due, paid: paid + b.paid);
}

/// Only contributions that are still active count towards anyone's figures.
Iterable<ContributionBalance> _counted(Iterable<ContributionBalance> all) =>
    all.where((b) => b.active);

/// Totals per currency; amounts in different currencies are never added.
Map<String, ContributionTotals> totalsByCurrency(
  Iterable<ContributionBalance> balances, {
  ContributionKind? kind,
}) {
  final result = <String, ContributionTotals>{};
  for (final b in _counted(balances)) {
    if (kind != null && b.kind != kind) continue;
    result[b.currency] = (result[b.currency] ?? const ContributionTotals())
        .plus(b);
  }
  return result;
}

/// A member's position, with the monthly and special contributions apart.
class MemberContributionSummary {
  const MemberContributionSummary({
    this.monthly = const ContributionTotals(),
    this.special = const ContributionTotals(),
    required this.currency,
    this.hasOtherCurrencies = false,
  });

  final ContributionTotals monthly;
  final ContributionTotals special;
  final String currency;

  /// The member also has contributions in another currency, not shown here.
  final bool hasOtherCurrencies;

  double get due => monthly.due + special.due;
  double get paid => monthly.paid + special.paid;
  double get outstanding => monthly.outstanding + special.outstanding;

  bool get hasAny => due > 0;
}

/// Each member's summary in [currency], keyed by choir member id.
Map<String, MemberContributionSummary> summariseByMember(
  Iterable<ContributionBalance> balances, {
  String currency = 'TZS',
}) {
  final monthly = <String, ContributionTotals>{};
  final special = <String, ContributionTotals>{};
  final others = <String>{};
  for (final b in _counted(balances)) {
    if (b.currency != currency) {
      others.add(b.memberId);
      continue;
    }
    final into = b.kind == ContributionKind.monthly ? monthly : special;
    into[b.memberId] = (into[b.memberId] ?? const ContributionTotals()).plus(b);
  }
  final ids = {...monthly.keys, ...special.keys, ...others};
  return {
    for (final id in ids)
      id: MemberContributionSummary(
        monthly: monthly[id] ?? const ContributionTotals(),
        special: special[id] ?? const ContributionTotals(),
        currency: currency,
        hasOtherCurrencies: others.contains(id),
      ),
  };
}

/// The filters on the contributions list.
enum ContributionFilter { all, monthly, special, paid, partial, unpaid }

bool matchesFilter(ContributionBalance b, ContributionFilter filter) {
  switch (filter) {
    case ContributionFilter.all:
      return true;
    case ContributionFilter.monthly:
      return b.kind == ContributionKind.monthly;
    case ContributionFilter.special:
      return b.kind == ContributionKind.special;
    case ContributionFilter.paid:
      return b.state == PayState.paid;
    case ContributionFilter.partial:
      return b.state == PayState.partial;
    case ContributionFilter.unpaid:
      return b.state == PayState.unpaid;
  }
}

/// The single currency to show when a choir only uses one, else the most used.
String mainCurrency(Iterable<ContributionBalance> balances) {
  final counts = <String, int>{};
  for (final b in balances) {
    counts[b.currency] = (counts[b.currency] ?? 0) + 1;
  }
  if (counts.isEmpty) return 'TZS';
  return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}
