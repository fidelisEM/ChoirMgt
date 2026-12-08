import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/attendance_marks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('everyone starts not marked, which is not the same as absent', () {
    final m = AttendanceMarks(['a', 'b', 'c']);
    expect(m.total, 3);
    expect(m.unmarked, 3);
    expect(m.marked, 0);
    expect(m.count(AttendanceStatus.absent), 0);
    expect(m['a'], isNull);
  });

  test('counts each status and what is left', () {
    final m = AttendanceMarks(['a', 'b', 'c', 'd']);
    m.set('a', AttendanceStatus.present);
    m.set('b', AttendanceStatus.late);
    m.set('c', AttendanceStatus.absent);
    expect(m.count(AttendanceStatus.present), 1);
    expect(m.count(AttendanceStatus.late), 1);
    expect(m.count(AttendanceStatus.absent), 1);
    expect(m.unmarked, 1);
    expect(m.marked, 3);
    expect(m.unmarkedIds, ['d']);
  });

  test('tapping a name toggles present and back to not marked', () {
    final m = AttendanceMarks(['a']);
    m.togglePresent('a');
    expect(m['a'], AttendanceStatus.present);
    m.togglePresent('a');
    expect(m['a'], isNull);
    m.set('a', AttendanceStatus.late);
    m.togglePresent('a');
    expect(m['a'], AttendanceStatus.present);
  });

  test('marks several at once, and clears them', () {
    final m = AttendanceMarks(['a', 'b', 'c']);
    m.setAll(['a', 'b'], AttendanceStatus.present);
    expect(m.count(AttendanceStatus.present), 2);
    m.setAll(m.ids, null);
    expect(m.unmarked, 3);
  });

  test('someone not in the list cannot be marked', () {
    final m = AttendanceMarks(['a']);
    m.set('zzz', AttendanceStatus.present);
    expect(m.total, 1);
    expect(m['zzz'], isNull);
  });

  test('unmarked members are saved as absent', () {
    final m = AttendanceMarks(['a', 'b']);
    m.set('a', AttendanceStatus.late);
    expect(m.saved('a'), AttendanceStatus.late);
    expect(m.saved('b'), AttendanceStatus.absent);
  });
}
