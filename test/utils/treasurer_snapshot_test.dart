import 'package:choir_management_system/models/treasurer_report_model.dart';
import 'package:choir_management_system/utils/treasurer_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> contribution(
  String title,
  String due,
  num asked,
  num paid, {
  String currency = 'TZS',
}) => {
  'title': title,
  'kind': 'special',
  'scope_level': 'choir',
  'due_date': due,
  'currency': currency,
  'parties': 10,
  'unpaid': 4,
  'due': asked,
  'paid': paid,
};

TreasurerReport sample({List<Map<String, dynamic>>? received}) =>
    TreasurerReport.fromJson({
      'from': '2026-11-01',
      'to': '2026-11-30',
      'level': 'choir',
      'choirs': 1,
      'member_received':
          received ??
          [
            {
              'currency': 'TZS',
              'received': 80000,
              'payments': 8,
              'counted': 70000,
            },
            {'currency': 'USD', 'received': 500, 'payments': 1, 'counted': 0},
          ],
      'member_contributions': [
        contribution('Overdue', '2026-11-20', 100000, 40000),
        contribution('Soon', '2026-12-05', 50000, 0),
        contribution('Later', '2027-02-01', 30000, 0),
        contribution('Paid', '2026-11-10', 20000, 20000),
        contribution('Dollars', '2026-11-25', 100, 0, currency: 'USD'),
      ],
      'members_owing': [
        {'member': 'A', 'choir': 'X', 'currency': 'TZS', 'outstanding': 90000},
        {'member': 'B', 'choir': 'X', 'currency': 'USD', 'outstanding': 100},
        {'member': 'C', 'choir': 'X', 'currency': 'TZS', 'outstanding': 50000},
        {'member': 'D', 'choir': 'X', 'currency': 'TZS', 'outstanding': 40000},
        {'member': 'E', 'choir': 'X', 'currency': 'TZS', 'outstanding': 30000},
      ],
      'review': [
        {'currency': 'TZS', 'payments': 2, 'amount': 5000},
      ],
    });

void main() {
  final now = DateTime(2026, 11, 27);

  test('the main currency is the one with most money received', () {
    expect(TreasurerSnapshot.mainCurrency(sample()), 'TZS');
    final usdHeavy = sample(
      received: [
        {'currency': 'TZS', 'received': 10, 'payments': 1, 'counted': 0},
        {'currency': 'USD', 'received': 500, 'payments': 1, 'counted': 0},
      ],
    );
    expect(TreasurerSnapshot.mainCurrency(usdHeavy), 'USD');
  });

  test('nothing received falls back to a currency that has contributions', () {
    expect(TreasurerSnapshot.mainCurrency(sample(received: [])), 'TZS');
  });

  test('figures are for one currency only', () {
    final s = TreasurerSnapshot.from(sample(), 'TZS', now);
    expect(s.received, 80000);
    expect(s.counted, 70000);
    expect(s.notCounted, 10000);
    expect(s.owed, 60000 + 50000 + 30000);
    expect(s.reviewCount, 2);
    expect(s.reviewAmount, 5000);
  });

  test('what is due within 14 days or past due is listed soonest first', () {
    final s = TreasurerSnapshot.from(sample(), 'TZS', now);
    expect(s.dueSoon.map((c) => c.title), ['Overdue', 'Soon']);
    expect(s.overdue, 1);
  });

  test('a fully paid contribution is never due soon', () {
    final s = TreasurerSnapshot.from(sample(), 'TZS', now);
    expect(s.dueSoon.any((c) => c.title == 'Paid'), isFalse);
  });

  test('the top three who owe are in this currency', () {
    final s = TreasurerSnapshot.from(sample(), 'TZS', now);
    expect(s.topOwing.map((x) => x.name), ['A', 'C', 'D']);
  });

  test('the collected share is paid over asked', () {
    final s = TreasurerSnapshot.from(sample(), 'TZS', now);
    expect(s.collectedShare, closeTo(60000 / 200000, 0.0001));
  });
}
