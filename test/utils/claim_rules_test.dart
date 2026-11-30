import 'package:choir_management_system/models/payment_claim_model.dart';
import 'package:choir_management_system/utils/claim_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 27, 15);

  test('a good report has no problem', () {
    expect(
      claimProblem(
        amount: 20000,
        paidOn: DateTime(2026, 11, 20),
        method: 'mobilePayment',
        now: now,
      ),
      isNull,
    );
  });

  test('no amount, zero, negative or silly amounts are refused', () {
    for (final a in [null, 0.0, -5.0, 2000000000.0]) {
      expect(
        claimProblem(amount: a, paidOn: now, method: 'cash', now: now),
        'clErrAmount',
      );
    }
  });

  test('a way of paying is needed', () {
    expect(
      claimProblem(amount: 1, paidOn: now, method: null, now: now),
      'clErrMethod',
    );
    expect(
      claimProblem(amount: 1, paidOn: now, method: '', now: now),
      'clErrMethod',
    );
  });

  test('today is fine, tomorrow is not, a year ago is the limit', () {
    expect(
      claimProblem(amount: 1, paidOn: now, method: 'cash', now: now),
      isNull,
    );
    expect(
      claimProblem(
        amount: 1,
        paidOn: DateTime(2026, 11, 28),
        method: 'cash',
        now: now,
      ),
      'clErrFuture',
    );
    expect(
      claimProblem(
        amount: 1,
        paidOn: DateTime(2025, 11, 27),
        method: 'cash',
        now: now,
      ),
      isNull,
    );
    expect(
      claimProblem(
        amount: 1,
        paidOn: DateTime(2025, 11, 26),
        method: 'cash',
        now: now,
      ),
      'clErrOld',
    );
  });

  test('a different amount needs a note, the same one does not', () {
    expect(needsNoteForAmount(reported: 20000, confirmed: 20000), isFalse);
    expect(needsNoteForAmount(reported: 20000, confirmed: 15000), isTrue);
    expect(needsNoteForAmount(reported: 20000.001, confirmed: 20000), isFalse);
  });

  test('a report is read with its choir and state', () {
    final c = PaymentClaim.fromJson({
      'id': 'c1',
      'choir_id': 'x',
      'choirs': {'name': 'Burka'},
      'member_id': 'm',
      'user_id': 'u',
      'amount': 20000,
      'currency': 'TZS',
      'method': 'mobilePayment',
      'reference': 'MP123',
      'paid_on': '2026-11-20',
      'status': 'pending',
      'created_at': '2026-11-21T08:00:00Z',
      'intended_assignment_id': null,
    });
    expect(c.choirName, 'Burka');
    expect(c.pending, isTrue);
    expect(c.assignmentId, '');
    expect(
      PaymentClaim.fromJson({
        ...{
          'id': 'c2',
          'choir_id': 'x',
          'member_id': 'm',
          'user_id': 'u',
          'amount': 1,
          'currency': 'TZS',
          'method': 'cash',
          'paid_on': '2026-11-20',
          'status': 'confirmed',
        },
      }).status,
      ClaimStatus.confirmed,
    );
  });
}
