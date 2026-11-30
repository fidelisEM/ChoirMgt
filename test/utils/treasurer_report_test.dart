import 'package:choir_management_system/models/treasurer_report_model.dart';
import 'package:choir_management_system/utils/report_period.dart';
import 'package:choir_management_system/utils/treasurer_report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

TreasurerReport sample() => TreasurerReport.fromJson({
  'from': '2026-11-01',
  'to': '2026-11-30',
  'level': 'parish',
  'choirs': 2,
  'member_received': [
    {'currency': 'TZS', 'received': 80000, 'payments': 8, 'counted': 70000},
    {'currency': 'USD', 'received': 50, 'payments': 1, 'counted': 0},
  ],
  'member_by_method': [
    {'currency': 'TZS', 'method': 'cash', 'amount': 60000, 'payments': 6},
    {
      'currency': 'TZS',
      'method': 'mobilePayment',
      'amount': 20000,
      'payments': 2,
    },
  ],
  'member_by_month': [
    {'currency': 'TZS', 'month': '2026-11', 'amount': 80000},
  ],
  'member_by_choir': [
    {'currency': 'TZS', 'choir': 'Burka', 'amount': 80000, 'payments': 8},
  ],
  'member_reversed': [
    {'currency': 'TZS', 'amount': 2000, 'payments': 1},
  ],
  'choir_received': [
    {'currency': 'TZS', 'received': 150000, 'payments': 2, 'counted': 100000},
  ],
  'choir_by_choir': [],
  'choir_reversed': [],
  'member_contributions': [
    {
      'title': 'Monthly dues',
      'kind': 'monthly',
      'scope_level': 'parish',
      'due_date': '2026-11-30',
      'currency': 'TZS',
      'parties': 10,
      'unpaid': 3,
      'due': 100000,
      'paid': 70000,
    },
  ],
  'choir_contributions': [
    {
      'title': 'Jimbo levy',
      'kind': 'special',
      'scope_level': 'diocese',
      'due_date': null,
      'currency': 'TZS',
      'parties': 2,
      'unpaid': 1,
      'due': 200000,
      'paid': 100000,
    },
  ],
  'members_owing': [
    {
      'member': 'Asha',
      'choir': 'Burka',
      'currency': 'TZS',
      'outstanding': 10000,
    },
  ],
  'choirs_owing': [
    {'choir': 'Usa River', 'currency': 'TZS', 'outstanding': 100000},
  ],
  'review': [
    {'currency': 'TZS', 'amount': 3000, 'payments': 1},
  ],
});

String t(String k) => k;

void main() {
  test('every currency in the report is listed, none is added to another', () {
    expect(sample().currencies, ['TZS', 'USD']);
  });

  test('received splits into counted and not counted', () {
    final r = sample().memberReceived.first;
    expect(r.received, 80000);
    expect(r.counted, 70000);
    expect(r.notCounted, 10000);
  });

  test('the report for one currency has only that currency', () {
    final tzs = reportSections(sample(), 'TZS', t);
    final usd = reportSections(sample(), 'USD', t);
    final tzsCells = tzs.expand((s) => s.rows.expand((r) => r)).toList();
    final usdCells = usd.expand((s) => s.rows.expand((r) => r)).toList();
    expect(tzsCells, contains('80,000'));
    expect(tzsCells, isNot(contains('50')));
    expect(usdCells, contains('50'));
    expect(usdCells, isNot(contains('80,000')));
  });

  test('member and choir contributions are separate tables', () {
    final titles = reportSections(sample(), 'TZS', t).map((s) => s.title);
    expect(
      titles,
      containsAll(['trMemberContributions', 'trChoirContributions']),
    );
    final member = reportSections(
      sample(),
      'TZS',
      t,
    ).firstWhere((s) => s.title == 'trMemberContributions');
    expect(member.rows.single.first, 'Monthly dues');
    expect(member.rows.single[5], '30,000');
    expect(member.rows.single.last, '70%');
  });

  test('a section with nothing in it is left out', () {
    final titles = reportSections(sample(), 'USD', t).map((s) => s.title);
    expect(titles, isNot(contains('trMemberContributions')));
  });

  test('the stacked sheet has a title, the period and each table', () {
    final s = reportSections(sample(), 'TZS', t);
    final sheet = stackedSheet(
      title: 'Report',
      period: '1 Nov – 30 Nov',
      currency: 'TZS',
      sections: s,
    );
    expect(sheet.rows.first, ['Report']);
    expect(sheet.rows[1], ['1 Nov – 30 Nov', 'TZS']);
    expect(sheet.headerRows, isNotEmpty);
    for (final i in sheet.headerRows) {
      expect(sheet.rows[i].length, greaterThan(1));
    }
  });

  group('periods', () {
    final now = DateTime(2026, 11, 26);
    test('this month', () {
      final p = periodRange(ReportPeriod.thisMonth, now);
      expect(p.from, DateTime(2026, 11, 1));
      expect(p.to, DateTime(2026, 11, 30));
    });
    test('last month crosses the year', () {
      final p = periodRange(ReportPeriod.lastMonth, DateTime(2026, 1, 15));
      expect(p.from, DateTime(2025, 12, 1));
      expect(p.to, DateTime(2025, 12, 31));
    });
    test('this year', () {
      final p = periodRange(ReportPeriod.thisYear, now);
      expect(p.from, DateTime(2026, 1, 1));
      expect(p.to, DateTime(2026, 12, 31));
    });
  });
}
