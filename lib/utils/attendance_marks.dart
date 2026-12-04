import '../models/models.dart';

/// Who has been marked present, late or absent so far at a session. A member
/// nobody has looked at yet is "not marked", which is different from absent.
class AttendanceMarks {
  AttendanceMarks(Iterable<String> memberIds)
    : _marks = {for (final id in memberIds) id: null};

  final Map<String, AttendanceStatus?> _marks;

  final Map<String, String> _reasons = {};

  Iterable<String> get ids => _marks.keys;
  int get total => _marks.length;

  AttendanceStatus? operator [](String id) => _marks[id];

  /// Why an excused member is away.
  String? reason(String id) => _reasons[id];

  /// A [reason] is kept only with [AttendanceStatus.excused].
  void set(String id, AttendanceStatus? status, {String? reason}) {
    if (!_marks.containsKey(id)) return;
    _marks[id] = status;
    if (status == AttendanceStatus.excused && reason != null) {
      _reasons[id] = reason;
    } else {
      _reasons.remove(id);
    }
  }

  /// A tap on the name: present, or back to not marked when already present.
  void togglePresent(String id) {
    set(
      id,
      _marks[id] == AttendanceStatus.present ? null : AttendanceStatus.present,
    );
  }

  void setAll(Iterable<String> ids, AttendanceStatus? status) {
    for (final id in ids) {
      set(id, status);
    }
  }

  int count(AttendanceStatus status) =>
      _marks.values.where((s) => s == status).length;

  int get unmarked => _marks.values.where((s) => s == null).length;
  int get marked => total - unmarked;

  List<String> get unmarkedIds => [
    for (final e in _marks.entries)
      if (e.value == null) e.key,
  ];

  /// What gets saved: members left unmarked are saved as absent, once the
  /// leader has agreed to that.
  AttendanceStatus saved(String id) => _marks[id] ?? AttendanceStatus.absent;
}
