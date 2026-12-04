import 'package:choir_management_system/utils/month_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a normal month key becomes a readable label', () {
    expect(monthLabel('2026-03'), 'Mar 2026');
    expect(monthLabel('2026-12'), 'Dec 2026');
    expect(monthLabel('2026-01'), 'Jan 2026');
  });

  test('something that is not a YYYY-MM key is returned unchanged', () {
    expect(monthLabel('not-a-month'), 'not-a-month');
    expect(monthLabel('2026-13'), '2026-13');
    expect(monthLabel('2026'), '2026');
  });
}
