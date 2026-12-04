import '../models/financial_report_model.dart';

/// One labelled figure in a currency's block. [percent] figures are shown as
/// a percentage, the others as an amount in the block's currency.
class MoneyRow {
  const MoneyRow(this.label, this.value, {this.percent = false});

  final String label;
  final double value;
  final bool percent;
}

/// One currency's figures for a report. Reports hold one block per currency
/// the choir has used and never add two currencies' amounts together.
class MoneyBlock {
  const MoneyBlock(this.currency, this.rows);

  final String currency;
  final List<MoneyRow> rows;

  /// A figure as text: "TZS 1,500.00" or "86.5%".
  String text(MoneyRow row) => row.percent
      ? '${row.value.toStringAsFixed(1)}%'
      : amountText(currency, row.value);
}

/// "TZS 1,500.00": the amount always with its own currency.
String amountText(String currency, double value) {
  final fixed = value.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${value < 0 ? '-' : ''}$currency $whole.${parts[1]}';
}

double _num(Object? v) => v is num ? v.toDouble() : 0;

/// What members owe and have paid, per currency, from a membership report.
/// The figures come from the contributions (the same source as the Treasurer
/// Report), not from the old stored member columns, which go stale.
List<MoneyBlock> membershipMoney(Map<String, dynamic> report) {
  final by = report['by_currency'];
  if (by is! Map) return const [];
  final keys = by.keys.map((k) => '$k').toList()..sort();
  return [
    for (final c in keys)
      MoneyBlock(c, [
        MoneyRow('Due', _num((by[c] as Map)['due'])),
        MoneyRow('Paid', _num((by[c] as Map)['paid'])),
        MoneyRow('Outstanding', _num((by[c] as Map)['outstanding'])),
        MoneyRow(
          'Collection rate',
          _num((by[c] as Map)['collection_rate']),
          percent: true,
        ),
      ]),
  ];
}

/// Payments received and what is still owed, per currency, from a financial
/// report.
List<MoneyBlock> financialMoney(Map<String, dynamic> report) {
  final by = report['by_currency'];
  if (by is! Map) return const [];
  final keys = by.keys.map((k) => '$k').toList()..sort();
  return [
    for (final c in keys)
      if (by[c] is CurrencyFinancials)
        MoneyBlock(c, [
          MoneyRow('Total recorded', (by[c] as CurrencyFinancials).totalAmount),
          MoneyRow('Completed', (by[c] as CurrencyFinancials).completedAmount),
          MoneyRow('Pending', (by[c] as CurrencyFinancials).pendingAmount),
          MoneyRow('Refunded', (by[c] as CurrencyFinancials).refundedAmount),
          MoneyRow(
            'Outstanding',
            (by[c] as CurrencyFinancials).totalOutstanding,
          ),
          MoneyRow(
            'Collection rate',
            (by[c] as CurrencyFinancials).collectionRate,
            percent: true,
          ),
        ])
      else if (by[c] is Map)
        MoneyBlock(c, [
          MoneyRow('Total recorded', _num((by[c] as Map)['total_amount'])),
          MoneyRow('Completed', _num((by[c] as Map)['completed_amount'])),
          MoneyRow('Pending', _num((by[c] as Map)['pending_amount'])),
          MoneyRow('Refunded', _num((by[c] as Map)['refunded_amount'])),
          MoneyRow('Outstanding', _num((by[c] as Map)['total_outstanding'])),
          MoneyRow(
            'Collection rate',
            _num((by[c] as Map)['collection_rate']),
            percent: true,
          ),
        ]),
  ];
}

/// The choir overview's money: the financial part of its detailed data.
List<MoneyBlock> overviewMoney(Map<String, dynamic> report) {
  final detailed = report['detailed_data'];
  final financial = detailed is Map ? detailed['financial'] : null;
  return financial is Map<String, dynamic>
      ? financialMoney(financial)
      : const [];
}

/// "TZS" for a payment row, or an empty string when none is recorded. A
/// missing currency is shown as missing, never guessed.
String paymentCurrency(Map<String, dynamic> payment) =>
    '${payment['currency'] ?? ''}';
