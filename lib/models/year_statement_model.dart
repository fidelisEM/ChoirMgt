double _n(Object? v) => ((v ?? 0) as num).toDouble();

/// One contribution on a statement: what was asked, what was paid towards it
/// in the year and by the end of it, and what was still owed.
class StatementObligation {
  const StatementObligation({
    required this.title,
    required this.kind,
    required this.currency,
    required this.dueDate,
    required this.status,
    required this.asked,
    required this.paidInYear,
    required this.paidToEnd,
    required this.outstanding,
  });

  factory StatementObligation.fromJson(Map<String, dynamic> j) =>
      StatementObligation(
        title: '${j['title'] ?? ''}',
        kind: '${j['kind'] ?? ''}',
        currency: '${j['currency']}',
        dueDate: DateTime.tryParse('${j['due_date'] ?? ''}'),
        status: '${j['status'] ?? 'active'}',
        asked: _n(j['asked']),
        paidInYear: _n(j['paid_in_year']),
        paidToEnd: _n(j['paid_to_end']),
        outstanding: _n(j['outstanding']),
      );

  final String title;
  final String kind;
  final String currency;
  final DateTime? dueDate;
  final String status;
  final double asked;
  final double paidInYear;
  final double paidToEnd;

  /// Still owed on 31 December.
  final double outstanding;
}

/// A payment made in the year, with its official receipt number when a valid
/// one exists and how much of it was counted towards a contribution.
class StatementPayment {
  const StatementPayment({
    required this.date,
    required this.amount,
    required this.currency,
    required this.method,
    required this.reference,
    required this.receiptNo,
    required this.counted,
  });

  factory StatementPayment.fromJson(Map<String, dynamic> j) => StatementPayment(
    date: DateTime.parse('${j['date']}'),
    amount: _n(j['amount']),
    currency: '${j['currency']}',
    method: '${j['method'] ?? ''}',
    reference: '${j['reference'] ?? ''}',
    receiptNo: j['receipt_no'] == null ? '' : '${j['receipt_no']}',
    counted: _n(j['counted']),
  );

  final DateTime date;
  final double amount;
  final String currency;
  final String method;
  final String reference;
  final String receiptNo;
  final double counted;

  double get notCounted => amount > counted ? amount - counted : 0;
}

class StatementReversal {
  const StatementReversal({
    required this.date,
    required this.amount,
    required this.currency,
    required this.reference,
    required this.reason,
  });

  factory StatementReversal.fromJson(Map<String, dynamic> j) =>
      StatementReversal(
        date: DateTime.parse('${j['date']}'),
        amount: _n(j['amount']),
        currency: '${j['currency']}',
        reference: '${j['reference'] ?? ''}',
        reason: '${j['reason'] ?? ''}',
      );

  final DateTime date;
  final double amount;
  final String currency;
  final String reference;
  final String reason;
}

class StatementTotals {
  const StatementTotals({
    required this.currency,
    required this.asked,
    required this.paidInYear,
    required this.outstanding,
    required this.received,
    required this.counted,
    required this.reversed,
  });

  factory StatementTotals.fromJson(Map<String, dynamic> j) => StatementTotals(
    currency: '${j['currency']}',
    asked: _n(j['asked']),
    paidInYear: _n(j['paid_in_year']),
    outstanding: _n(j['outstanding']),
    received: _n(j['received']),
    counted: _n(j['counted']),
    reversed: _n(j['reversed']),
  );

  final String currency;
  final double asked;
  final double paidInYear;
  final double outstanding;
  final double received;
  final double counted;
  final double reversed;

  double get notCounted => received > counted ? received - counted : 0;
}

/// A year-end statement of account for a member or a choir (migration 063).
class YearStatement {
  const YearStatement({
    required this.year,
    required this.kind,
    required this.generatedAt,
    required this.name,
    required this.registration,
    required this.choir,
    required this.parish,
    required this.diocese,
    required this.country,
    required this.obligations,
    required this.payments,
    required this.reversed,
    required this.totals,
  });

  factory YearStatement.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> map(Object? v) =>
        Map<String, dynamic>.from((v ?? const {}) as Map);
    List<Map<String, dynamic>> list(String k) => [
      for (final r in (j[k] as List? ?? const []))
        Map<String, dynamic>.from(r as Map),
    ];
    final who = map(j['subject']);
    final ch = map(j['choir']);
    return YearStatement(
      year: (j['year'] as num).toInt(),
      kind: '${j['kind']}',
      generatedAt: DateTime.tryParse('${j['generated_at'] ?? ''}')?.toLocal(),
      name: '${who['name'] ?? ''}',
      registration: '${who['registration'] ?? ''}',
      choir: '${ch['name'] ?? ''}',
      parish: '${ch['parish'] ?? ''}',
      diocese: '${ch['diocese'] ?? ''}',
      country: '${ch['country'] ?? ''}',
      obligations: list(
        'obligations',
      ).map(StatementObligation.fromJson).toList(),
      payments: list('payments').map(StatementPayment.fromJson).toList(),
      reversed: list('reversed').map(StatementReversal.fromJson).toList(),
      totals: list('totals').map(StatementTotals.fromJson).toList(),
    );
  }

  final int year;

  /// 'member' or 'choir'.
  final String kind;
  final DateTime? generatedAt;
  final String name;
  final String registration;
  final String choir;
  final String parish;
  final String diocese;
  final String country;
  final List<StatementObligation> obligations;
  final List<StatementPayment> payments;
  final List<StatementReversal> reversed;
  final List<StatementTotals> totals;

  List<String> get currencies => [for (final t in totals) t.currency];

  bool get isEmpty =>
      obligations.isEmpty && payments.isEmpty && reversed.isEmpty;
}
