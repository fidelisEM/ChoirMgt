import 'package:choir_management_system/utils/membership_report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

String t(String k) => k;

void main() {
  test('counts and the currency-correct balance appear in the summary', () {
    final s = membershipReportSections(
      totalMembers: 40,
      activeMembers: 32,
      inactiveMembers: 5,
      suspendedMembers: 3,
      growthByMonth: {'2026-02': 2, '2026-01': 5},
      members: [],
      balance: (due: 400000.0, paid: 250000.0, outstanding: 150000.0),
      currency: 'TZS',
      t: t,
    );
    final summary = s.first;
    expect(summary.rows, [
      ['totalMembers', '40'],
      ['active', '32'],
      ['inactive', '5'],
      ['reportSuspendedFilter', '3'],
      ['trAsked', '400,000'],
      ['frCompleted', '250,000'],
      ['ctOutstanding', '150,000'],
    ]);
  });

  test(
    'a choir with no contributions in this currency has no balance rows',
    () {
      final s = membershipReportSections(
        totalMembers: 5,
        activeMembers: 5,
        inactiveMembers: 0,
        suspendedMembers: 0,
        growthByMonth: {},
        members: [],
        balance: null,
        currency: 'USD',
        t: t,
      );
      expect(s.first.rows, [
        ['totalMembers', '5'],
        ['active', '5'],
        ['inactive', '0'],
        ['reportSuspendedFilter', '0'],
      ]);
      expect(s, hasLength(1));
    },
  );

  test('growth is shown oldest month first', () {
    final s = membershipReportSections(
      totalMembers: 7,
      activeMembers: 7,
      inactiveMembers: 0,
      suspendedMembers: 0,
      growthByMonth: {'2026-03': 2, '2026-01': 5},
      members: [],
      balance: null,
      currency: 'TZS',
      t: t,
    );
    final growth = s.firstWhere((x) => x.title == 'mrGrowth');
    expect(growth.rows, [
      ['Jan 2026', '5'],
      ['Mar 2026', '2'],
    ]);
  });

  test('the member list carries through untouched', () {
    final s = membershipReportSections(
      totalMembers: 1,
      activeMembers: 1,
      inactiveMembers: 0,
      suspendedMembers: 0,
      growthByMonth: {},
      members: [
        {
          'name': 'Asha',
          'registration': 'CH-001',
          'status': 'active',
          'joined': '1 Jan 2026',
        },
      ],
      balance: null,
      currency: 'TZS',
      t: t,
    );
    final list = s.firstWhere((x) => x.title == 'members');
    expect(list.rows.single, ['Asha', 'CH-001', 'active', '1 Jan 2026']);
  });
}
