import 'package:choir_management_system/models/finance_model.dart';
import 'package:choir_management_system/utils/cash_book_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

CashBook sample() => CashBook.fromJson({
  'currency': 'TZS',
  'from': '2026-11-01',
  'to': '2026-11-30',
  'brought_forward': 10000,
  'total_in': 8000,
  'total_out': 3000,
  'closing_balance': 15000,
  'opening': {'amount': 10000, 'as_of': '2026-10-01'},
  'entries': [
    {
      'date': '2026-11-02',
      'kind': 'receipt',
      'title': 'Asha',
      'reference': 'MP1',
      'in': 8000,
      'out': 0,
      'balance': 18000,
      'id': 'a',
    },
    {
      'date': '2026-11-05',
      'kind': 'expense',
      'title': 'Hall rent',
      'reference': null,
      'in': 0,
      'out': 3000,
      'balance': 15000,
      'id': 'b',
    },
  ],
  'closings': [
    {
      'date': '2026-11-05',
      'book_balance': 15000,
      'counted': 14500,
      'difference': -500,
      'note': 'short',
    },
  ],
  'last_closed': '2026-11-05',
});

String t(String k) => k;

void main() {
  balanceTests();
  unitTests();
  test('the book is read as the database gave it', () {
    final b = sample();
    expect(b.hasOpening, isTrue);
    expect(b.openingAmount, 10000);
    expect(b.entries, hasLength(2));
    expect(b.closings.single.difference, -500);
    expect(b.lastClosed, DateTime(2026, 11, 5));
  });

  test('brought forward plus in minus out is the closing balance', () {
    final b = sample();
    expect(b.broughtForward + b.totalIn - b.totalOut, b.closingBalance);
    expect(b.entries.last.balance, b.closingBalance);
  });

  test('each line carries its running balance into the sheet', () {
    final s = cashBookSections(sample(), t);
    final lines = s.firstWhere((x) => x.title == 'cbEntries');
    expect(lines.rows[0], [
      '2 Nov 2026',
      'cbKind_receipt',
      'Asha',
      'MP1',
      '8,000',
      '',
      '18,000',
    ]);
    expect(lines.rows[1][5], '3,000');
    expect(lines.rows[1].last, '15,000');
  });

  test('closed days show what was counted and the difference', () {
    final s = cashBookSections(sample(), t);
    final closed = s.firstWhere((x) => x.title == 'cbClosedDays');
    expect(closed.rows.single, [
      '5 Nov 2026',
      '15,000',
      '14,500',
      '-500',
      'short',
    ]);
  });

  test('a book with no lines still has its summary', () {
    final empty = CashBook.fromJson({
      'currency': 'TZS',
      'from': '2026-11-01',
      'to': '2026-11-30',
      'brought_forward': 0,
      'total_in': 0,
      'total_out': 0,
      'closing_balance': 0,
      'opening': null,
      'entries': [],
      'closings': [],
      'last_closed': null,
    });
    expect(empty.hasOpening, isFalse);
    expect(cashBookSections(empty, t).first.rows, hasLength(4));
  });
}

void balanceTests() {
  test('the balance at the end of a day comes from the lines up to it', () {
    final b = sample();
    expect(b.balanceOn(DateTime(2026, 11, 1)), 10000);
    expect(b.balanceOn(DateTime(2026, 11, 2)), 18000);
    expect(b.balanceOn(DateTime(2026, 11, 4)), 18000);
    expect(b.balanceOn(DateTime(2026, 11, 5)), 15000);
    expect(b.balanceOn(DateTime(2026, 11, 30)), 15000);
  });

  test('a day outside the period has no balance here', () {
    final b = sample();
    expect(b.balanceOn(DateTime(2026, 10, 31)), isNull);
    expect(b.balanceOn(DateTime(2026, 12, 1)), isNull);
  });
}

void unitTests() {
  UnitCashSummary unit() => UnitCashSummary.fromJson({
    'currency': 'TZS',
    'from': '2026-11-01',
    'to': '2026-11-30',
    'level': 'parish',
    'choirs': [
      {
        'choir': 'Burka',
        'received': 80000,
        'remitted': 20000,
        'spent': 10000,
        'held': 50000,
      },
      {
        'choir': 'Moshi',
        'received': 30000,
        'remitted': 0,
        'spent': 0,
        'held': 30000,
      },
    ],
    'totals': {
      'received': 110000,
      'remitted': 20000,
      'spent': 10000,
      'held': 80000,
    },
    'collected_total': 20000,
    'unit_spent': 5000,
    'unit_balance': 15000,
    'collected': [
      {
        'day': '2026-11-09',
        'choir': 'Burka',
        'title': 'Parish levy',
        'reference': 'R1',
        'amount': 20000,
        'running': 20000,
      },
    ],
  });

  test('the unit totals equal the sum of the choirs', () {
    final u = unit();
    expect(u.choirs.fold<double>(0, (s, c) => s + c.received), u.received);
    expect(u.choirs.fold<double>(0, (s, c) => s + c.held), u.held);
    for (final c in u.choirs) {
      expect(c.received - c.remitted - c.spent, c.held);
    }
  });

  test('the unit sheet has totals, each choir and what the unit collected', () {
    final s = unitCashSections(unit(), t);
    expect(s.map((x) => x.title), [
      'ucTotals',
      'ucByChoir',
      'ucCollectedLines',
    ]);
    expect(s[1].rows.first, ['Burka', '80,000', '20,000', '10,000', '50,000']);
    expect(s[2].rows.single, [
      '9 Nov 2026',
      'Burka',
      'Parish levy',
      'R1',
      '20,000',
      '20,000',
    ]);
  });

  test('the unit sheet shows what the unit itself spent and its balance', () {
    final totals = unitCashSections(unit(), t).first;
    expect(
      totals.rows.any((r) => r[0] == 'ucUnitSpent' && r[1] == '5,000'),
      isTrue,
    );
    expect(
      totals.rows.any((r) => r[0] == 'ucUnitBalance' && r[1] == '15,000'),
      isTrue,
    );
  });

  test('a unit that collected nothing has no collected table', () {
    final u = UnitCashSummary.fromJson({
      'currency': 'TZS',
      'from': '2026-11-01',
      'to': '2026-11-30',
      'choirs': [],
      'totals': {},
      'collected_total': 0,
      'collected': [],
    });
    expect(unitCashSections(u, t).map((x) => x.title), [
      'ucTotals',
      'ucByChoir',
    ]);
  });
}
