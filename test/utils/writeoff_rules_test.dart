import 'package:choir_management_system/models/waiver_model.dart';
import 'package:choir_management_system/utils/writeoff_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a part or all of what is owed can be written off with a reason', () {
    expect(
      writeOffProblem(
        amount: 2000,
        outstanding: 5000,
        reason: 'left the choir',
      ),
      isNull,
    );
    expect(
      writeOffProblem(amount: 5000, outstanding: 5000, reason: 'ill'),
      isNull,
    );
  });

  test('more than is owed is refused', () {
    expect(
      writeOffProblem(amount: 5001, outstanding: 5000, reason: 'x'),
      'woErrTooMuch',
    );
  });

  test('no amount, zero or negative is refused', () {
    for (final a in [null, 0.0, -10.0]) {
      expect(
        writeOffProblem(amount: a, outstanding: 5000, reason: 'x'),
        'woErrAmount',
      );
    }
  });

  test('a reason is always needed', () {
    expect(
      writeOffProblem(amount: 100, outstanding: 5000, reason: '   '),
      'woErrReason',
    );
  });

  test('a write-off is read with whether it was undone', () {
    final w = Waiver.fromJson({
      'id': 'w',
      'kind': 'member',
      'contribution_id': 'c',
      'member_assignment_id': 'a',
      'amount': 3000,
      'currency': 'TZS',
      'due_before': 5000,
      'reason': 'ill',
      'created_at': '2026-11-20T08:00:00Z',
    });
    expect(w.undone, isFalse);
    expect(w.assignmentId, 'a');
    final u = Waiver.fromJson({
      'id': 'w2',
      'kind': 'choir',
      'contribution_id': 'c',
      'choir_assignment_id': 'b',
      'amount': 1,
      'currency': 'TZS',
      'due_before': 2,
      'reason': 'r',
      'undone_at': '2026-11-21T08:00:00Z',
      'undo_reason': 'mistake',
    });
    expect(u.undone, isTrue);
    expect(u.assignmentId, 'b');
  });
}
