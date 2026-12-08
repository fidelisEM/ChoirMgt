import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/project_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectModel project({
  ProjectStatus status = ProjectStatus.active,
  int manual = 0,
  DateTime? ends,
}) => ProjectModel(
  id: 'p',
  choirId: 'c',
  title: 'Retreat',
  status: status,
  manualProgress: manual,
  endsOn: ends,
);

ProjectTask task(bool done, {DateTime? due}) =>
    ProjectTask(id: 't', projectId: 'p', title: 't', done: done, dueOn: due);

ProjectExpense expense(double amount) => ProjectExpense(
  id: 'e',
  projectId: 'p',
  description: 'x',
  amount: amount,
  spentOn: DateTime(2026),
);

void main() {
  group('projectProgress', () {
    test('follows the tasks when there are some', () {
      expect(
        projectProgress(project(), [
          task(true),
          task(true),
          task(false),
          task(false),
        ]),
        50,
      );
    });

    test('uses the manual figure when there are no tasks', () {
      expect(projectProgress(project(manual: 30), []), 30);
    });

    test('a completed project is 100', () {
      expect(
        projectProgress(project(status: ProjectStatus.completed), [
          task(false),
        ]),
        100,
      );
    });

    test('typed progress never reaches 100 before completion', () {
      expect(projectProgress(project(manual: 250), []), 99);
      expect(projectProgress(project(manual: 100), []), 99);
      expect(projectProgress(project(manual: 40), []), 40);
    });
  });

  group('BudgetSummary', () {
    test('adds up spending against the budget', () {
      final summary = BudgetSummary.from(100000, [
        expense(30000),
        expense(20000),
      ]);
      expect(summary.spent, 50000);
      expect(summary.remaining, 50000);
      expect(summary.usedPercent, 50);
      expect(summary.overspent, isFalse);
    });

    test('flags overspending', () {
      final summary = BudgetSummary.from(10000, [expense(15000)]);
      expect(summary.overspent, isTrue);
      expect(summary.remaining, -5000);
    });

    test('spending against no budget counts as fully used', () {
      expect(BudgetSummary.from(0, [expense(1)]).usedPercent, 100);
      expect(BudgetSummary.from(0, []).usedPercent, 0);
    });
  });

  group('late and overdue', () {
    final now = DateTime(2026, 11, 20);

    test('a project is late after its end date, unless finished', () {
      expect(project(ends: DateTime(2026, 11, 10)).isLate(now), isTrue);
      expect(project(ends: DateTime(2026, 11, 30)).isLate(now), isFalse);
      expect(
        project(
          status: ProjectStatus.completed,
          ends: DateTime(2026, 11, 10),
        ).isLate(now),
        isFalse,
      );
    });

    test('a task is overdue until it is done', () {
      expect(task(false, due: DateTime(2026, 11, 10)).isOverdue(now), isTrue);
      expect(task(true, due: DateTime(2026, 11, 10)).isOverdue(now), isFalse);
      expect(task(false).isOverdue(now), isFalse);
    });

    test('the overview counts them', () {
      final overview = ProjectsOverview.from(
        [
          project(),
          project(status: ProjectStatus.completed),
          project(ends: DateTime(2026, 11, 1)),
        ],
        [task(false, due: DateTime(2026, 11, 5)), task(true)],
        now,
      );
      expect(overview.active, 2);
      expect(overview.completed, 1);
      expect(overview.late, 1);
      expect(overview.overdueTasks, 1);
    });
  });

  group('ProjectModel', () {
    test('a members row has no budget', () {
      final p = ProjectModel.fromJson({
        'id': 'p',
        'choir_id': 'c',
        'title': 'Choir retreat',
        'status': 'on_hold',
        'starts_on': '2026-12-01',
        'manual_progress': 10,
      });
      expect(p.budget, isNull);
      expect(p.status, ProjectStatus.onHold);
      expect(p.startsOn, DateTime(2026, 12));
    });
  });
}
