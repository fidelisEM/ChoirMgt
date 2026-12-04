import 'dart:io';

import 'package:choir_management_system/models/financial_report_model.dart';
import 'package:choir_management_system/utils/report_money.dart';
import 'package:flutter_test/flutter_test.dart';

CurrencyFinancials fin(String c, {double done = 100, double owed = 40}) =>
    CurrencyFinancials(
      currency: c,
      totalAmount: done + 20,
      completedAmount: done,
      pendingAmount: 20,
      refundedAmount: 0,
      totalOutstanding: owed,
      byType: const {},
      byMethod: const {},
      byMonth: const {},
      topPayers: const [],
      due: done + owed,
      paid: done,
    );

void main() {
  group('amounts', () {
    test('an amount always carries its own currency', () {
      expect(amountText('TZS', 1500), 'TZS 1,500.00');
      expect(amountText('USD', 1234567.5), 'USD 1,234,567.50');
      expect(amountText('KES', 0), 'KES 0.00');
      expect(amountText('TZS', -250), '-TZS 250.00');
    });

    test('a payment without a currency shows none, never a guess', () {
      expect(paymentCurrency({'amount': 5}), '');
      expect(paymentCurrency({'currency': 'USD'}), 'USD');
    });
  });

  group('financial report', () {
    test('one block per currency, in order, never combined', () {
      final blocks = financialMoney({
        'by_currency': {
          'USD': fin('USD', done: 10, owed: 1),
          'TZS': fin('TZS'),
        },
      });
      expect(blocks.map((b) => b.currency), ['TZS', 'USD']);
      final tzs = blocks.first;
      expect(
        tzs.text(tzs.rows.firstWhere((r) => r.label == 'Completed')),
        'TZS 100.00',
      );
      final usd = blocks.last;
      expect(
        usd.text(usd.rows.firstWhere((r) => r.label == 'Completed')),
        'USD 10.00',
      );
      // The USD block holds only USD amounts (at most 10 + 20 recorded), and
      // the TZS block never includes them.
      expect(
        usd.rows.where((r) => !r.percent).every((r) => r.value <= 30),
        isTrue,
      );
      expect(
        tzs.rows.firstWhere((r) => r.label == 'Total recorded').value,
        120,
      );
    });

    test('the collection rate is a percentage', () {
      final b = financialMoney({
        'by_currency': {'TZS': fin('TZS')},
      }).single;
      final rate = b.rows.firstWhere((r) => r.percent);
      expect(b.text(rate), endsWith('%'));
      expect(rate.value, closeTo(100 / 140 * 100, 0.01));
    });

    test('a report with no figures gives no blocks', () {
      expect(financialMoney({}), isEmpty);
      expect(financialMoney({'by_currency': {}}), isEmpty);
    });
  });

  group('membership report', () {
    test(
      'what is due, paid and owed comes per currency from the contributions',
      () {
        final blocks = membershipMoney({
          'by_currency': {
            'TZS': {
              'due': 1000,
              'paid': 600,
              'outstanding': 400,
              'collection_rate': 60.0,
            },
            'USD': {
              'due': 10,
              'paid': 10,
              'outstanding': 0,
              'collection_rate': 100.0,
            },
          },
        });
        expect(blocks.map((b) => b.currency), ['TZS', 'USD']);
        final tzs = blocks.first;
        expect(tzs.text(tzs.rows[2]), 'TZS 400.00');
        expect(tzs.text(tzs.rows[3]), '60.0%');
        expect(blocks.last.text(blocks.last.rows[2]), 'USD 0.00');
      },
    );

    test('the old stored member columns are never used', () {
      final blocks = membershipMoney({
        'summary': {'total_outstanding': 999999, 'total_paid': 999999},
        'members': [
          {'outstanding_fees': 5, 'total_paid': 5},
        ],
      });
      expect(blocks, isEmpty);
    });
  });

  test('the overview takes its money from the financial part', () {
    final blocks = overviewMoney({
      'detailed_data': {
        'financial': {
          'by_currency': {'TZS': fin('TZS')},
        },
      },
    });
    expect(blocks.single.currency, 'TZS');
    expect(overviewMoney({}), isEmpty);
  });

  test('no export prints a fixed "KSH" any more', () {
    for (final f in [
      'lib/services/export_service.dart',
      'lib/services/report_service.dart',
      'lib/services/notification_service.dart',
      'lib/utils/helpers.dart',
      'lib/utils/constants.dart',
    ]) {
      expect(File(f).readAsStringSync().contains('KSH'), isFalse, reason: f);
    }
  });

  test('exports no longer read the stale member balance columns', () {
    final s = File('lib/services/export_service.dart').readAsStringSync();
    expect(s.contains("member['outstanding_fees']"), isFalse);
    expect(s.contains("member['total_paid']"), isFalse);
  });
}
