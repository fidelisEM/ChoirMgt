import 'package:choir_management_system/utils/report_dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the period starts at the beginning of its first day, as a UTC instant',
    () {
      final s = DateTime.parse(periodStart(DateTime(2026, 12, 1, 15, 30)));
      expect(s, DateTime(2026, 12, 1).toUtc());
      expect(s.isUtc, isTrue);
    },
  );

  test(
    'the end limit is the start of the day after, so the last day is included',
    () {
      final e = DateTime.parse(periodEndExclusive(DateTime(2026, 12, 31, 9)));
      expect(e, DateTime(2027, 1, 1).toUtc());
      // A payment late on the 31st is before the limit.
      expect(DateTime(2026, 12, 31, 23, 59).toUtc().isBefore(e), isTrue);
      // One on 1 January is not.
      expect(DateTime(2027, 1, 1, 0, 1).toUtc().isBefore(e), isFalse);
    },
  );

  test('month and year ends roll over correctly', () {
    expect(
      DateTime.parse(periodEndExclusive(DateTime(2028, 2, 29))),
      DateTime(2028, 3, 1).toUtc(),
    );
    expect(
      DateTime.parse(periodEndExclusive(DateTime(2026, 11, 30))),
      DateTime(2026, 12, 1).toUtc(),
    );
  });

  test('a date column gets a date with no time', () {
    expect(dateOnly(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
    expect(dateOnly(DateTime(2026, 12, 31)), '2026-12-31');
  });
}
