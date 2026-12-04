/// The checks on a payment report before it is sent, the same ones the
/// database makes. Returns the translation key of the problem, or null when
/// the report can be sent.
String? claimProblem({
  required double? amount,
  required DateTime? paidOn,
  required String? method,
  required DateTime now,
}) {
  if (amount == null || amount <= 0 || amount > 1000000000) {
    return 'clErrAmount';
  }
  if (method == null || method.isEmpty) return 'clErrMethod';
  if (paidOn == null) return 'clErrDate';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(paidOn.year, paidOn.month, paidOn.day);
  if (day.isAfter(today)) return 'clErrFuture';
  if (day.isBefore(today.subtract(const Duration(days: 365)))) {
    return 'clErrOld';
  }
  return null;
}

/// What a treasurer must give when the amount they confirm is not the amount
/// the member reported.
bool needsNoteForAmount({
  required double reported,
  required double confirmed,
}) => (reported - confirmed).abs() > 0.004;
