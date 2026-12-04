/// Dates for filtering records by a report period.
///
/// A period is a first and a last day. Payments carry a time, so "up to the
/// last day" must reach the end of that day, and the limits must be sent as
/// real instants (with a time zone), not as local clock times with none:
/// otherwise payments made on the last day are left out, and in a time zone
/// ahead of UTC so are those in the first hours of the first day.

/// The start of [day] in the device's time zone, as a UTC instant. Use it as
/// "from" with a greater-or-equal filter.
String periodStart(DateTime day) =>
    DateTime(day.year, day.month, day.day).toUtc().toIso8601String();

/// The start of the day AFTER [day], as a UTC instant. Use it as "to" with a
/// strictly-less-than filter, so the whole of [day] is included.
String periodEndExclusive(DateTime day) =>
    DateTime(day.year, day.month, day.day + 1).toUtc().toIso8601String();

/// "2026-12-31", for columns that hold a date without a time.
String dateOnly(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
