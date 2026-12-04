/// The checks on a write-off before it is sent, the same ones the database
/// makes. Returns the translation key of the problem, or null when it can be
/// sent. Only what is still owed can be written off, never what was paid.
String? writeOffProblem({
  required double? amount,
  required double outstanding,
  required String reason,
}) {
  if (amount == null || amount <= 0) return 'woErrAmount';
  if (amount > outstanding + 0.004) return 'woErrTooMuch';
  if (reason.trim().isEmpty) return 'woErrReason';
  return null;
}
