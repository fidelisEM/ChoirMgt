/// The periods a report can cover.
enum ReportPeriod { thisMonth, lastMonth, thisYear, custom }

/// The first and last day of [period], as of [now]. For a custom period the
/// caller supplies the range.
({DateTime from, DateTime to}) periodRange(ReportPeriod period, DateTime now) {
  switch (period) {
    case ReportPeriod.thisMonth:
      return (
        from: DateTime(now.year, now.month, 1),
        to: DateTime(now.year, now.month + 1, 0),
      );
    case ReportPeriod.lastMonth:
      return (
        from: DateTime(now.year, now.month - 1, 1),
        to: DateTime(now.year, now.month, 0),
      );
    case ReportPeriod.thisYear:
      return (from: DateTime(now.year, 1, 1), to: DateTime(now.year, 12, 31));
    case ReportPeriod.custom:
      return (from: DateTime(now.year, now.month, 1), to: now);
  }
}
