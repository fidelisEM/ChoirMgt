import 'package:choir_management_system/models/financial_report_model.dart';
import 'package:choir_management_system/utils/financial_report_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

CurrencyFinancials sample() => const CurrencyFinancials(
  currency: 'TZS',
  totalAmount: 20000,
  completedAmount: 15000,
  pendingAmount: 5000,
  refundedAmount: 0,
  totalOutstanding: 3000,
  byType: {'monthly': 10000, 'special': 5000},
  byMethod: {'cash': 8000, 'mobilePayment': 7000},
  byMonth: {'2026-02': 5000, '2026-01': 10000},
  topPayers: [PayerAmount(name: 'Baraka', amount: 5000)],
  due: 20000,
  paid: 15000,
);

String t(String k) => k;

void main() {
  test('the summary never mixes currencies: one call, one currency', () {
    final s = financialReportSections(sample(), t);
    final summary = s.first;
    expect(summary.title, 'frSummary');
    expect(summary.rows[0], ['frTotalRecorded', '20,000']);
    expect(summary.rows[4], ['ctOutstanding', '3,000']);
    expect(summary.rows[5], ['trCollected', '75%']);
  });

  test(
    'payment type uses the contribution-type words, not the method words',
    () {
      final s = financialReportSections(sample(), t);
      final byType = s.firstWhere((x) => x.title == 'frByType');
      expect(byType.rows, [
        ['portalTypeMonthly', '10,000'],
        ['portalTypeSpecial', '5,000'],
      ]);
    },
  );

  test('months are shown oldest first', () {
    final s = financialReportSections(sample(), t);
    final byMonth = s.firstWhere((x) => x.title == 'frByMonth');
    expect(byMonth.rows, [
      ['Jan 2026', '10,000'],
      ['Feb 2026', '5,000'],
    ]);
  });

  test('empty breakdowns are left out rather than shown as blank tables', () {
    const empty = CurrencyFinancials(
      currency: 'TZS',
      totalAmount: 0,
      completedAmount: 0,
      pendingAmount: 0,
      refundedAmount: 0,
      totalOutstanding: 0,
      byType: {},
      byMethod: {},
      byMonth: {},
      topPayers: [],
    );
    final s = financialReportSections(empty, t);
    expect(s, hasLength(1));
    expect(s.single.title, 'frSummary');
  });

  test(
    'a payer with no recorded name falls back to a label, not a blank row',
    () {
      const f = CurrencyFinancials(
        currency: 'TZS',
        totalAmount: 1000,
        completedAmount: 1000,
        pendingAmount: 0,
        refundedAmount: 0,
        totalOutstanding: 0,
        byType: {},
        byMethod: {},
        byMonth: {},
        topPayers: [PayerAmount(name: '', amount: 1000)],
      );
      final s = financialReportSections(f, t);
      final top = s.firstWhere((x) => x.title == 'frTopPayers');
      expect(top.rows.single.first, 'reportUnknownFallback');
    },
  );
}
