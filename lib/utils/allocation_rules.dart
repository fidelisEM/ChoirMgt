/// How a payment is counted towards what someone owes. These are the same
/// rules the database enforces (migration 055); the app uses them to decide
/// what to count when a payment is recorded and what to tell the person.
///
/// They apply alike to a member's payment and to a choir's payment, which are
/// kept as two separate kinds of transaction and never mixed.

/// What happens to a payment against one obligation.
class AllocationPlan {
  const AllocationPlan({
    required this.allocate,
    required this.unallocated,
    required this.currencyMismatch,
  });

  /// Counted towards the obligation straight away.
  final double allocate;

  /// Kept, not counted, and listed for review.
  final double unallocated;

  /// The payment is in another currency, so nothing is counted until someone
  /// allocates it on purpose and says how much of it is used.
  final bool currencyMismatch;

  /// Whether someone has to look at this payment.
  bool get needsReview => unallocated > 0;

  /// The payment was more than was owed (not just in the wrong currency).
  bool get isOverpayment => !currencyMismatch && unallocated > 0;
}

/// Counts as much of the payment as is still owed, in the obligation's own
/// currency. The rest is kept as unallocated. A payment in another currency is
/// never converted: all of it stays unallocated.
AllocationPlan planAllocation({
  required double paymentAmount,
  required String paymentCurrency,
  required double outstanding,
  required String obligationCurrency,
}) {
  if (paymentCurrency != obligationCurrency) {
    return AllocationPlan(
      allocate: 0,
      unallocated: paymentAmount,
      currencyMismatch: true,
    );
  }
  final owed = outstanding < 0 ? 0.0 : outstanding;
  final use = paymentAmount < owed ? paymentAmount : owed;
  return AllocationPlan(
    allocate: use,
    unallocated: paymentAmount - use,
    currencyMismatch: false,
  );
}

/// One allocation, with whether its payment is still valid.
class AllocationEntry {
  const AllocationEntry({required this.amount, required this.paymentValid});

  final double amount;

  /// False once the payment was reversed or voided.
  final bool paymentValid;
}

/// Total paid on an obligation: only allocations of valid payments count.
double totalPaid(Iterable<AllocationEntry> entries) =>
    entries.where((e) => e.paymentValid).fold(0.0, (sum, e) => sum + e.amount);

/// What is left to pay; never below zero.
double outstandingOf(double due, double paid) => due > paid ? due - paid : 0;

/// Whether an allocation of [amount] fits: it cannot take more from the
/// payment than is unallocated, nor count for more than is still owed.
String? checkAllocation({
  required double paymentUsed,
  required double paymentUnallocated,
  required double amount,
  required double outstanding,
}) {
  if (paymentUsed <= 0 || amount <= 0) return 'amount';
  if (paymentUsed > paymentUnallocated + 0.001) return 'payment';
  if (amount > outstanding + 0.001) return 'owed';
  return null;
}

/// The number printed on a receipt: the date and the start of the payment's
/// id, so it is the same every time it is printed.
String receiptNumber(String paymentId, DateTime date) {
  String two(int n) => n.toString().padLeft(2, '0');
  final short = paymentId.replaceAll('-', '').toUpperCase();
  final tail = short.length >= 6
      ? short.substring(0, 6)
      : short.padRight(6, '0');
  return 'R-${date.year}${two(date.month)}${two(date.day)}-$tail';
}
