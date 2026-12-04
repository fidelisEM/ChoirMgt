import 'package:choir_management_system/models/contribution_model.dart';
import 'package:choir_management_system/utils/allocation_rules.dart';
import 'package:choir_management_system/utils/contribution_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('member payments', () {
    test('a partial payment is counted at once and the rest is still owed', () {
      final plan = planAllocation(
        paymentAmount: 2000,
        paymentCurrency: 'TZS',
        outstanding: 5000,
        obligationCurrency: 'TZS',
      );
      expect(plan.allocate, 2000);
      expect(plan.unallocated, 0);
      expect(plan.needsReview, isFalse);
      expect(
        outstandingOf(
          5000,
          totalPaid([
            AllocationEntry(amount: plan.allocate, paymentValid: true),
          ]),
        ),
        3000,
      );
    });

    test('an instalment after a partial payment completes it', () {
      final first = planAllocation(
        paymentAmount: 2000,
        paymentCurrency: 'TZS',
        outstanding: 5000,
        obligationCurrency: 'TZS',
      );
      final second = planAllocation(
        paymentAmount: 3000,
        paymentCurrency: 'TZS',
        outstanding: 5000 - first.allocate,
        obligationCurrency: 'TZS',
      );
      expect(second.allocate, 3000);
      expect(second.unallocated, 0);
    });

    test(
      'an overpayment is kept as unallocated and flagged, not discarded',
      () {
        final plan = planAllocation(
          paymentAmount: 8000,
          paymentCurrency: 'TZS',
          outstanding: 5000,
          obligationCurrency: 'TZS',
        );
        expect(plan.allocate, 5000);
        expect(plan.unallocated, 3000);
        expect(plan.isOverpayment, isTrue);
        expect(plan.needsReview, isTrue);
        // Nothing is lost: counted + kept = what was paid.
        expect(plan.allocate + plan.unallocated, 8000);
      },
    );

    test('paying something already settled keeps it all unallocated', () {
      final plan = planAllocation(
        paymentAmount: 1000,
        paymentCurrency: 'TZS',
        outstanding: 0,
        obligationCurrency: 'TZS',
      );
      expect(plan.allocate, 0);
      expect(plan.unallocated, 1000);
    });

    test('a payment in another currency is never converted or counted', () {
      final plan = planAllocation(
        paymentAmount: 10,
        paymentCurrency: 'USD',
        outstanding: 25000,
        obligationCurrency: 'TZS',
      );
      expect(plan.currencyMismatch, isTrue);
      expect(plan.allocate, 0);
      expect(plan.unallocated, 10);
      expect(plan.isOverpayment, isFalse);
      expect(plan.needsReview, isTrue);
    });

    test('an explicit allocation must fit the payment and what is owed', () {
      // 10 USD paid, counted as 25,000 TZS by the person allocating it.
      expect(
        checkAllocation(
          paymentUsed: 10,
          paymentUnallocated: 10,
          amount: 25000,
          outstanding: 25000,
        ),
        isNull,
      );
      expect(
        checkAllocation(
          paymentUsed: 11,
          paymentUnallocated: 10,
          amount: 25000,
          outstanding: 25000,
        ),
        'payment',
      );
      expect(
        checkAllocation(
          paymentUsed: 10,
          paymentUnallocated: 10,
          amount: 30000,
          outstanding: 25000,
        ),
        'owed',
      );
      expect(
        checkAllocation(
          paymentUsed: 0,
          paymentUnallocated: 10,
          amount: 1,
          outstanding: 5,
        ),
        'amount',
      );
    });
  });

  group('choir payments are separate from member payments', () {
    test('the same rules apply to a choir payment', () {
      final partial = planAllocation(
        paymentAmount: 40000,
        paymentCurrency: 'TZS',
        outstanding: 100000,
        obligationCurrency: 'TZS',
      );
      expect(partial.allocate, 40000);
      final over = planAllocation(
        paymentAmount: 150000,
        paymentCurrency: 'TZS',
        outstanding: 100000,
        obligationCurrency: 'TZS',
      );
      expect(over.unallocated, 50000);
      final foreign = planAllocation(
        paymentAmount: 40,
        paymentCurrency: 'EUR',
        outstanding: 100000,
        obligationCurrency: 'TZS',
      );
      expect(foreign.currencyMismatch, isTrue);
    });

    test('a choir payment never changes what any member owes', () {
      final member = ContributionBalance(
        assignmentId: 'm1',
        contributionId: 'c1',
        choirId: 'x',
        memberId: 'a',
        kind: ContributionKind.monthly,
        title: 't',
        currency: 'TZS',
        active: true,
        due: 5000,
        paid: 0,
      );
      final choirBefore = ChoirContributionBalance(
        assignmentId: 'k1',
        contributionId: 'c2',
        choirId: 'x',
        choirName: 'X',
        kind: ContributionKind.special,
        title: 't',
        currency: 'TZS',
        active: true,
        due: 100000,
        paid: 0,
      );
      final choirAfter = ChoirContributionBalance(
        assignmentId: 'k1',
        contributionId: 'c2',
        choirId: 'x',
        choirName: 'X',
        kind: ContributionKind.special,
        title: 't',
        currency: 'TZS',
        active: true,
        due: 100000,
        paid: 100000,
      );
      final memberTotals = totalsByCurrency([member]);
      expect(totalsByCurrency([choirBefore])['TZS']!.outstanding, 100000);
      expect(totalsByCurrency([choirAfter])['TZS']!.outstanding, 0);
      // The member's figures are the same whatever the choir has paid.
      expect(memberTotals['TZS']!.outstanding, 5000);
      expect(summariseByMember([member])['a']!.outstanding, 5000);
    });
  });

  group('totals come from valid allocations only', () {
    test('a reversed payment stops counting', () {
      final entries = [
        const AllocationEntry(amount: 3000, paymentValid: true),
        const AllocationEntry(amount: 2000, paymentValid: false),
      ];
      expect(totalPaid(entries), 3000);
      expect(outstandingOf(5000, totalPaid(entries)), 2000);
    });

    test('outstanding is never negative', () {
      expect(outstandingOf(1000, 1500), 0);
    });
  });

  group('receipts', () {
    test('the receipt number is stable and readable', () {
      final n = receiptNumber(
        '3f2c9a1e-0000-4000-8000-000000000001',
        DateTime(2026, 11, 26),
      );
      expect(n, 'R-20261126-3F2C9A');
      expect(
        receiptNumber(
          '3f2c9a1e-0000-4000-8000-000000000001',
          DateTime(2026, 11, 26),
        ),
        n,
      );
    });
  });
}
