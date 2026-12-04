const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Turns a "YYYY-MM" key (as the reports group payments and members by
/// month) into "Mon YYYY", e.g. "2026-03" -> "Mar 2026". A key that is not
/// in that shape is returned unchanged rather than guessed at.
String monthLabel(String key) {
  final parts = key.split('-');
  if (parts.length != 2) return key;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) return key;
  return '${_monthNames[month - 1]} $year';
}
