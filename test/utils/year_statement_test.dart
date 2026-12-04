import 'package:choir_management_system/models/year_statement_model.dart';
import 'package:choir_management_system/utils/year_statement_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

YearStatement sample() => YearStatement.fromJson({
  'year': 2026,
  'kind': 'member',
  'generated_at': '2027-01-02T08:00:00Z',
  'subject': {'name': 'Asha Mwita', 'registration': 'CH-014'},
  'choir': {
    'name': 'Burka',
    'parish': 'Burka',
    'diocese': 'Arusha',
    'country': 'Tanzania',
  },
  'obligations': [
    {
      'title': 'Monthly dues',
      'kind': 'monthly',
      'currency': 'TZS',
      'due_date': '2026-03-31',
      'status': 'active',
      'asked': 12000,
      'paid_in_year': 8000,
      'paid_to_end': 8000,
      'outstanding': 4000,
    },
    {
      'title': 'Old levy',
      'kind': 'special',
      'currency': 'TZS',
      'due_date': '2026-02-01',
      'status': 'closed',
      'asked': 5000,
      'paid_in_year': 0,
      'paid_to_end': 0,
      'outstanding': 5000,
    },
    {
      'title': 'Dollar fund',
      'kind': 'special',
      'currency': 'USD',
      'due_date': null,
      'status': 'active',
      'asked': 20,
      'paid_in_year': 20,
      'paid_to_end': 20,
      'outstanding': 0,
    },
  ],
  'payments': [
    {
      'date': '2026-03-10',
      'amount': 10000,
      'currency': 'TZS',
      'method': 'cash',
      'reference': 'R1',
      'receipt_no': 'RC-2026-0001',
      'counted': 8000,
    },
    {
      'date': '2026-06-01',
      'amount': 3000,
      'currency': 'TZS',
      'method': 'cash',
      'reference': '',
      'receipt_no': null,
      'counted': 0,
    },
  ],
  'reversed': [
    {
      'date': '2026-04-02',
      'amount': 1000,
      'currency': 'TZS',
      'reference': 'X',
      'reason': 'wrong member',
    },
  ],
  'totals': [
    {
      'currency': 'TZS',
      'asked': 17000,
      'paid_in_year': 8000,
      'outstanding': 4000,
      'received': 13000,
      'counted': 8000,
      'reversed': 1000,
    },
    {
      'currency': 'USD',
      'asked': 20,
      'paid_in_year': 20,
      'outstanding': 0,
      'received': 0,
      'counted': 0,
      'reversed': 0,
    },
  ],
});

String t(String k) => k;

void main() {
  test('the statement is read as the database gave it', () {
    final s = sample();
    expect(s.name, 'Asha Mwita');
    expect(s.currencies, ['TZS', 'USD']);
    expect(s.payments.first.receiptNo, 'RC-2026-0001');
    expect(s.payments.last.receiptNo, '');
    expect(s.isEmpty, isFalse);
  });

  test('what was not counted is received minus counted', () {
    final s = sample();
    expect(s.totals.first.notCounted, 5000);
    expect(s.payments.last.notCounted, 3000);
  });

  test('each currency has its own tables and none are mixed', () {
    final titles = yearStatementSections(
      sample(),
      t,
    ).map((x) => x.title).toList();
    expect(titles.where((x) => x.startsWith('TZS')), hasLength(4));
    expect(titles.where((x) => x.startsWith('USD')), hasLength(2));
    final usdContrib = yearStatementSections(
      sample(),
      t,
    ).firstWhere((x) => x.title == 'USD · ysContributions');
    expect(usdContrib.rows.single.first, 'Dollar fund');
  });

  test(
    'a payment without a valid receipt says so instead of inventing a number',
    () {
      final pay = yearStatementSections(
        sample(),
        t,
      ).firstWhere((x) => x.title == 'TZS · ysPayments');
      expect(pay.rows[0][1], 'RC-2026-0001');
      expect(pay.rows[1][1], 'ysNoReceipt');
    },
  );

  test('a closed contribution is not shown as owed', () {
    final c = yearStatementSections(
      sample(),
      t,
    ).firstWhere((x) => x.title == 'TZS · ysContributions');
    expect(c.rows[1].last, 'ysClosed');
    expect(c.rows[0].last, '4,000');
  });

  test('reversals are listed with the reason', () {
    final r = yearStatementSections(
      sample(),
      t,
    ).firstWhere((x) => x.title == 'TZS · trReversed');
    expect(r.rows.single, ['2 Apr 2026', 'X', '1,000', 'wrong member']);
  });

  test('an empty year is recognised', () {
    final e = YearStatement.fromJson({
      'year': 2026,
      'kind': 'member',
      'subject': {},
      'choir': {},
      'obligations': [],
      'payments': [],
      'reversed': [],
      'totals': [],
    });
    expect(e.isEmpty, isTrue);
    expect(yearStatementSections(e, t), isEmpty);
  });
}
