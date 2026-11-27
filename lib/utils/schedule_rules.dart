/// The first day of the month of [d].
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);

/// The title of a month's contribution: {month} and {year} are replaced; a
/// title with neither gets the month and year added, so every month has a
/// different name. Mirrors the database (migration 069); month names are in
/// English there.
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String scheduleTitle(String template, DateTime period) {
  final month = _months[period.month - 1];
  final year = '${period.year}';
  final t = template.trim();
  if (t.contains('{month}') || t.contains('{year}')) {
    return t.replaceAll('{month}', month).replaceAll('{year}', year);
  }
  return '$t $month $year';
}

/// The months a schedule has still to create, oldest first: from the month
/// after [lastPeriod] (or from [start] if nothing was created yet) up to and
/// including the month of [today], and never more than the last 12.
List<DateTime> periodsDue({
  required DateTime start,
  required DateTime? lastPeriod,
  required DateTime today,
}) {
  final end = monthStart(today);
  var first = lastPeriod == null
      ? monthStart(start)
      : DateTime(lastPeriod.year, lastPeriod.month + 1);
  final earliest = DateTime(end.year, end.month - 11);
  if (first.isBefore(earliest)) first = earliest;
  final out = <DateTime>[];
  for (
    var p = first;
    !p.isAfter(end) && out.length < 12;
    p = DateTime(p.year, p.month + 1)
  ) {
    out.add(p);
  }
  return out;
}

/// The due date of a month's contribution: [day] (1 to 28) of that month.
DateTime scheduleDueDate(DateTime period, int day) =>
    DateTime(period.year, period.month, day);
