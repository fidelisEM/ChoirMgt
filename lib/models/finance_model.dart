double _n(Object? v) => ((v ?? 0) as num).toDouble();

/// The kinds of expense a choir records.
const expenseCategories = [
  'rent',
  'uniforms',
  'transport',
  'music',
  'events',
  'welfare',
  'supplies',
  'printing',
  'other',
];

/// One line of the cash book.
class CashEntry {
  const CashEntry({
    required this.date,
    required this.kind,
    required this.title,
    required this.reference,
    required this.moneyIn,
    required this.moneyOut,
    required this.balance,
    required this.id,
  });

  factory CashEntry.fromJson(Map<String, dynamic> j) => CashEntry(
    date: DateTime.parse('${j['date']}'),
    kind: '${j['kind']}',
    title: '${j['title'] ?? ''}',
    reference: '${j['reference'] ?? ''}',
    moneyIn: _n(j['in']),
    moneyOut: _n(j['out']),
    balance: _n(j['balance']),
    id: '${j['id']}',
  );

  final DateTime date;

  /// 'receipt' (from a member), 'remittance' (paid to a wider unit) or
  /// 'expense'.
  final String kind;
  final String title;
  final String reference;
  final double moneyIn;
  final double moneyOut;

  /// The balance after this line.
  final double balance;
  final String id;
}

/// A day that was closed: what the book said and what was counted.
class CashClosing {
  const CashClosing({
    required this.date,
    required this.bookBalance,
    required this.counted,
    required this.difference,
    required this.note,
  });

  factory CashClosing.fromJson(Map<String, dynamic> j) => CashClosing(
    date: DateTime.parse('${j['date']}'),
    bookBalance: _n(j['book_balance']),
    counted: _n(j['counted']),
    difference: _n(j['difference']),
    note: '${j['note'] ?? ''}',
  );

  final DateTime date;
  final double bookBalance;
  final double counted;

  /// Counted minus the book: negative when cash is missing.
  final double difference;
  final String note;
}

/// A choir's cash book for a period and one currency.
class CashBook {
  const CashBook({
    required this.currency,
    required this.from,
    required this.to,
    required this.broughtForward,
    required this.totalIn,
    required this.totalOut,
    required this.closingBalance,
    required this.openingAmount,
    required this.openingAsOf,
    required this.entries,
    required this.closings,
    required this.lastClosed,
  });

  factory CashBook.fromJson(Map<String, dynamic> j) {
    final opening = j['opening'] as Map?;
    return CashBook(
      currency: '${j['currency']}',
      from: DateTime.parse('${j['from']}'),
      to: DateTime.parse('${j['to']}'),
      broughtForward: _n(j['brought_forward']),
      totalIn: _n(j['total_in']),
      totalOut: _n(j['total_out']),
      closingBalance: _n(j['closing_balance']),
      openingAmount: opening == null ? null : _n(opening['amount']),
      openingAsOf: opening == null
          ? null
          : DateTime.tryParse('${opening['as_of']}'),
      entries: [
        for (final e in (j['entries'] as List? ?? const []))
          CashEntry.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      closings: [
        for (final c in (j['closings'] as List? ?? const []))
          CashClosing.fromJson(Map<String, dynamic>.from(c as Map)),
      ],
      lastClosed: DateTime.tryParse('${j['last_closed'] ?? ''}'),
    );
  }

  final String currency;
  final DateTime from;
  final DateTime to;
  final double broughtForward;
  final double totalIn;
  final double totalOut;
  final double closingBalance;
  final double? openingAmount;
  final DateTime? openingAsOf;
  final List<CashEntry> entries;
  final List<CashClosing> closings;
  final DateTime? lastClosed;

  bool get hasOpening => openingAmount != null;

  /// What the book shows at the end of [day], when that day is inside the
  /// period shown; null for a day outside it.
  double? balanceOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    if (d.isBefore(DateTime(from.year, from.month, from.day)) ||
        d.isAfter(DateTime(to.year, to.month, to.day))) {
      return null;
    }
    var balance = broughtForward;
    for (final e in entries) {
      if (DateTime(e.date.year, e.date.month, e.date.day).isAfter(d)) break;
      balance = e.balance;
    }
    return balance;
  }
}

/// An expense as listed.
class ExpenseRow {
  const ExpenseRow({
    required this.id,
    required this.date,
    required this.amount,
    required this.currency,
    required this.category,
    required this.payee,
    required this.description,
    required this.method,
    required this.reference,
    required this.attachmentPath,
    required this.voided,
    required this.voidReason,
  });

  factory ExpenseRow.fromJson(Map<String, dynamic> j) => ExpenseRow(
    id: '${j['id']}',
    date: DateTime.parse('${j['expense_date']}'),
    amount: _n(j['amount']),
    currency: '${j['currency']}',
    category: '${j['category']}',
    payee: '${j['payee'] ?? ''}',
    description: '${j['description'] ?? ''}',
    method: '${j['method'] ?? ''}',
    reference: '${j['reference'] ?? ''}',
    attachmentPath: '${j['attachment_path'] ?? ''}',
    voided: j['status'] == 'void',
    voidReason: '${j['void_reason'] ?? ''}',
  );

  final String id;
  final DateTime date;
  final double amount;
  final String currency;
  final String category;
  final String payee;
  final String description;
  final String method;
  final String reference;
  final String attachmentPath;
  final bool voided;
  final String voidReason;
}

/// Money out in a period, for the treasurer's report.
class ExpenseTotals {
  const ExpenseTotals({required this.byCurrency, required this.byCategory});

  factory ExpenseTotals.fromJson(Map<String, dynamic> j) => ExpenseTotals(
    byCurrency: {
      for (final r in (j['by_currency'] as List? ?? const []))
        '${(r as Map)['currency']}': _n(r['amount']),
    },
    byCategory: [
      for (final r in (j['by_category'] as List? ?? const []))
        (
          currency: '${(r as Map)['currency']}',
          category: '${r['category']}',
          amount: _n(r['amount']),
        ),
    ],
  );

  static const empty = ExpenseTotals(byCurrency: {}, byCategory: []);

  final Map<String, double> byCurrency;
  final List<({String currency, String category, double amount})> byCategory;
}

/// One choir's money in a period, inside a wider unit's cash summary.
class UnitChoirCash {
  const UnitChoirCash({
    required this.choir,
    required this.received,
    required this.remitted,
    required this.spent,
    required this.held,
  });

  factory UnitChoirCash.fromJson(Map<String, dynamic> j) => UnitChoirCash(
    choir: '${j['choir']}',
    received: _n(j['received']),
    remitted: _n(j['remitted']),
    spent: _n(j['spent']),
    held: _n(j['held']),
  );

  final String choir;

  /// From its members.
  final double received;

  /// Paid up to a wider unit.
  final double remitted;
  final double spent;

  /// Received minus paid up minus spent.
  final double held;
}

/// What a wider unit itself collected from a choir.
class UnitCollection {
  const UnitCollection({
    required this.date,
    required this.choir,
    required this.title,
    required this.reference,
    required this.amount,
    required this.running,
  });

  factory UnitCollection.fromJson(Map<String, dynamic> j) => UnitCollection(
    date: DateTime.parse('${j['day']}'),
    choir: '${j['choir']}',
    title: '${j['title'] ?? ''}',
    reference: '${j['reference'] ?? ''}',
    amount: _n(j['amount']),
    running: _n(j['running']),
  );

  final DateTime date;
  final String choir;
  final String title;
  final String reference;
  final double amount;
  final double running;
}

/// The cash position of a parish, decania, jimbo or taifa for one currency:
/// each choir's figures, their totals, and what the unit collected itself.
class UnitCashSummary {
  const UnitCashSummary({
    required this.currency,
    required this.from,
    required this.to,
    required this.choirs,
    required this.received,
    required this.remitted,
    required this.spent,
    required this.held,
    required this.collectedTotal,
    required this.collected,
    this.unitSpent = 0,
    this.unitBalance,
  });

  factory UnitCashSummary.fromJson(Map<String, dynamic> j) {
    final t = Map<String, dynamic>.from((j['totals'] ?? const {}) as Map);
    return UnitCashSummary(
      currency: '${j['currency']}',
      from: DateTime.parse('${j['from']}'),
      to: DateTime.parse('${j['to']}'),
      choirs: [
        for (final c in (j['choirs'] as List? ?? const []))
          UnitChoirCash.fromJson(Map<String, dynamic>.from(c as Map)),
      ],
      received: _n(t['received']),
      remitted: _n(t['remitted']),
      spent: _n(t['spent']),
      held: _n(t['held']),
      collectedTotal: _n(j['collected_total']),
      collected: [
        for (final c in (j['collected'] as List? ?? const []))
          UnitCollection.fromJson(Map<String, dynamic>.from(c as Map)),
      ],
      unitSpent: _n(j['unit_spent']),
      unitBalance: j['unit_balance'] == null ? null : _n(j['unit_balance']),
    );
  }

  final String currency;
  final DateTime from;
  final DateTime to;
  final List<UnitChoirCash> choirs;
  final double received;
  final double remitted;
  final double spent;
  final double held;
  final double collectedTotal;
  final List<UnitCollection> collected;

  /// What the unit itself spent in the period, and the balance of its own
  /// cash book at the end of it.
  final double unitSpent;
  final double? unitBalance;
}
