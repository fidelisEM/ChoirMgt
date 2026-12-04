import 'package:choir_management_system/utils/financial_report_calc.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> payment({
  required double amount,
  String currency = 'TZS',
  String status = 'completed',
  String type = 'monthly',
  String method = 'cash',
  String date = '2026-03-10',
  String memberId = 'm1',
  String? payerName = 'Asha Mwita',
}) => {
  'amount': amount,
  'currency': currency,
  'status': status,
  'type': type,
  'method': method,
  'payment_date': date,
  'member_id': memberId,
  'choir_members': payerName == null
      ? null
      : {
          'registration_number': 'CH-001',
          'users': {'full_name': payerName},
        },
};

void main() {
  test('nothing in one currency is ever added to another currency', () {
    final result = financialsByCurrency([
      payment(amount: 10000, currency: 'TZS'),
      payment(amount: 50, currency: 'USD'),
    ], const {});

    expect(result.keys, unorderedEquals(['TZS', 'USD']));
    expect(result['TZS']!.totalAmount, 10000);
    expect(result['USD']!.totalAmount, 50);
    // Neither total ever contains a trace of the other currency's amount.
    expect(result['TZS']!.totalAmount, isNot(10050));
  });

  test(
    'a currency with no payments at all can still appear, from balances',
    () {
      final result = financialsByCurrency([], {
        'USD': (due: 100.0, paid: 20.0, outstanding: 80.0),
      });

      expect(result['USD']!.totalAmount, 0);
      expect(result['USD']!.totalOutstanding, 80.0);
    },
  );

  test('status buckets are kept apart and never counted twice', () {
    final result = financialsByCurrency([
      payment(amount: 1000, status: 'completed'),
      payment(amount: 2000, status: 'pending'),
      payment(amount: 500, status: 'refunded'),
    ], const {});
    final tzs = result['TZS']!;
    expect(tzs.completedAmount, 1000);
    expect(tzs.pendingAmount, 2000);
    expect(tzs.refundedAmount, 500);
    expect(tzs.totalAmount, 3500);
  });

  test('a missing currency on a row defaults to TZS instead of being lost', () {
    final result = financialsByCurrency([
      payment(amount: 1000, currency: ''),
    ], const {});
    expect(result.keys, ['TZS']);
    expect(result['TZS']!.totalAmount, 1000);
  });

  test('outstanding comes from the balances, not an inflated sum of due', () {
    final result = financialsByCurrency(
      [payment(amount: 5000, status: 'completed')],
      {'TZS': (due: 12000.0, paid: 5000.0, outstanding: 7000.0)},
    );
    expect(result['TZS']!.totalOutstanding, 7000.0);
  });

  test('the collection rate is what was paid over what was asked', () {
    final result = financialsByCurrency(
      [payment(amount: 7000, status: 'completed')],
      {'TZS': (due: 10000.0, paid: 7000.0, outstanding: 3000.0)},
    );
    expect(result['TZS']!.collectionRate, closeTo(70.0, 0.001));
    // Pending money is not yet paid, so it does not raise the rate.
    final withPending = financialsByCurrency(
      [
        payment(amount: 7000, status: 'completed'),
        payment(amount: 3000, status: 'pending'),
      ],
      {'TZS': (due: 10000.0, paid: 7000.0, outstanding: 3000.0)},
    );
    expect(withPending['TZS']!.collectionRate, closeTo(70.0, 0.001));
  });

  test('with nothing asked there is no rate to show, only zero', () {
    final result = financialsByCurrency([
      payment(amount: 5000, status: 'completed'),
    ], const {});
    expect(result['TZS']!.collectionRate, 0);
  });

  test('failed, cancelled and reversed payments are not recorded money', () {
    final result = financialsByCurrency([
      payment(amount: 4000, status: 'completed'),
      payment(amount: 9000, status: 'failed'),
      payment(amount: 2000, status: 'reversed'),
      payment(amount: 1000, status: 'pending'),
    ], const {});
    final f = result['TZS']!;
    expect(f.totalAmount, 5000);
    expect(f.completedAmount, 4000);
    expect(f.pendingAmount, 1000);
    expect(f.topPayers.fold<double>(0, (a, p) => a + p.amount), 4000);
  });

  test(
    'a currency with nothing recorded has a collection rate of zero, not NaN',
    () {
      final result = financialsByCurrency([], {
        'USD': (due: 0.0, paid: 0.0, outstanding: 0.0),
      });
      expect(result['USD']!.collectionRate, 0);
    },
  );

  test('type, method and month are grouped per currency, never merged', () {
    final result = financialsByCurrency([
      payment(
        amount: 1000,
        type: 'monthly',
        method: 'cash',
        date: '2026-01-05',
      ),
      payment(
        amount: 2000,
        type: 'special',
        method: 'mobilePayment',
        date: '2026-02-05',
      ),
      payment(
        amount: 500,
        currency: 'USD',
        type: 'monthly',
        method: 'cash',
        date: '2026-01-05',
      ),
    ], const {});

    expect(result['TZS']!.byType, {'monthly': 1000.0, 'special': 2000.0});
    expect(result['TZS']!.byMethod, {'cash': 1000.0, 'mobilePayment': 2000.0});
    expect(result['TZS']!.byMonth, {'2026-01': 1000.0, '2026-02': 2000.0});
    expect(result['USD']!.byType, {'monthly': 500.0});
  });

  test(
    'top payers are ranked by completed payments only, within their currency',
    () {
      final result = financialsByCurrency([
        payment(
          amount: 1000,
          memberId: 'a',
          payerName: 'Asha',
          status: 'completed',
        ),
        payment(
          amount: 5000,
          memberId: 'b',
          payerName: 'Baraka',
          status: 'completed',
        ),
        payment(
          amount: 9000,
          memberId: 'b',
          payerName: 'Baraka',
          status: 'pending',
        ),
        payment(
          amount: 200,
          memberId: 'a',
          payerName: 'Asha',
          status: 'completed',
        ),
        payment(
          amount: 7000,
          memberId: 'c',
          payerName: null,
          currency: 'USD',
          status: 'completed',
        ),
      ], const {});

      final tzsPayers = result['TZS']!.topPayers;
      expect(tzsPayers.map((p) => p.name), ['Baraka', 'Asha']);
      expect(tzsPayers.first.amount, 5000);
      expect(tzsPayers.last.amount, 1200);
      // Pending money is never counted towards a top payer.
      expect(tzsPayers.every((p) => p.amount < 9000), isTrue);
    },
  );

  test('top payers is capped at the given limit', () {
    final payments = [
      for (var i = 0; i < 15; i++)
        payment(amount: (i + 1) * 100, memberId: 'm$i', payerName: 'Member $i'),
    ];
    final result = financialsByCurrency(payments, const {}, topPayersLimit: 3);
    expect(result['TZS']!.topPayers, hasLength(3));
    expect(result['TZS']!.topPayers.first.amount, 1500);
  });

  test(
    'no payments and no balances gives an empty, not a crashing, result',
    () {
      expect(financialsByCurrency([], const {}), isEmpty);
    },
  );
}
