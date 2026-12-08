import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/project_directory.dart';
import 'package:choir_management_system/utils/project_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

ProjectTask task(String state, {DateTime? due}) => ProjectTask(
  id: state,
  projectId: 'p',
  title: state,
  status: state,
  done: state == 'completed',
  dueOn: due,
);

ProjectMilestone milestone(bool done) =>
    ProjectMilestone(id: '$done', projectId: 'p', title: 'm', achieved: done);

ProjectFunding funding(double amount, {bool voided = false}) => ProjectFunding(
  id: '$amount',
  projectId: 'p',
  amount: amount,
  currency: 'TZS',
  receivedOn: DateTime(2026, 12, 1),
  voidedAt: voided ? DateTime(2026, 12, 2) : null,
);

ProjectExpense expense(double amount, {bool voided = false}) => ProjectExpense(
  id: '$amount',
  projectId: 'p',
  description: 'x',
  amount: amount,
  spentOn: DateTime(2026, 12, 1),
  voidedAt: voided ? DateTime(2026, 12, 2) : null,
);

void main() {
  group('workflow actions', () {
    Set<ProjectAction> actions(
      ProjectStatus s, {
      bool manager = false,
      bool approver = false,
      bool coordinator = false,
      bool proposer = false,
      bool admin = false,
    }) => projectActionsFor(
      s,
      manager: manager,
      approver: approver,
      coordinator: coordinator,
      proposer: proposer,
      platformAdmin: admin,
    );

    test('a proposer can submit a draft or a rejected proposal', () {
      expect(
        actions(ProjectStatus.draft, proposer: true),
        contains(ProjectAction.submit),
      );
      expect(
        actions(ProjectStatus.rejected, manager: true),
        contains(ProjectAction.submit),
      );
      expect(
        actions(ProjectStatus.active, manager: true),
        isNot(contains(ProjectAction.submit)),
      );
    });

    test('an ordinary member can do nothing to a project', () {
      for (final s in ProjectStatus.values) {
        expect(actions(s), isEmpty);
      }
    });

    test('an approver decides on someone else\'s proposal', () {
      final a = actions(ProjectStatus.submitted, approver: true);
      expect(
        a,
        containsAll([
          ProjectAction.review,
          ProjectAction.approve,
          ProjectAction.reject,
        ]),
      );
    });

    test('nobody decides on their own proposal, a platform admin excepted', () {
      final own = actions(
        ProjectStatus.submitted,
        approver: true,
        proposer: true,
      );
      expect(own, isNot(contains(ProjectAction.approve)));
      expect(own, isNot(contains(ProjectAction.reject)));
      expect(own, isNot(contains(ProjectAction.review)));
      expect(
        actions(
          ProjectStatus.underReview,
          approver: true,
          proposer: true,
          admin: true,
        ),
        contains(ProjectAction.approve),
      );
    });

    test(
      'approval alone does not let you start; a manager or coordinator does',
      () {
        expect(
          actions(ProjectStatus.approved, approver: true),
          isNot(contains(ProjectAction.start)),
        );
        expect(
          actions(ProjectStatus.approved, manager: true),
          contains(ProjectAction.start),
        );
        expect(
          actions(ProjectStatus.planned, coordinator: true),
          contains(ProjectAction.start),
        );
      },
    );

    test('running projects can be paused, resumed or completed', () {
      expect(
        actions(ProjectStatus.active, manager: true),
        containsAll([ProjectAction.hold, ProjectAction.complete]),
      );
      expect(
        actions(ProjectStatus.onHold, coordinator: true),
        containsAll([ProjectAction.resume, ProjectAction.complete]),
      );
    });

    test('closed projects offer nothing: records are kept', () {
      expect(actions(ProjectStatus.completed, manager: true), isEmpty);
      expect(actions(ProjectStatus.cancelled, manager: true), isEmpty);
    });
  });

  group('closing', () {
    test('open tasks and milestones block it; done or cancelled do not', () {
      final b = closureBlockers(
        [
          task('completed'),
          task('cancelled'),
          task('blocked'),
          task('in_progress'),
        ],
        [milestone(true), milestone(false)],
      );
      expect(b.tasks, 2);
      expect(b.milestones, 1);
      final clear = closureBlockers(
        [task('completed'), task('cancelled')],
        [milestone(true)],
      );
      expect(clear.tasks, 0);
      expect(clear.milestones, 0);
    });
  });

  group('progress', () {
    const base = ProjectModel(
      id: 'p',
      choirId: 'c',
      title: 'T',
      status: ProjectStatus.active,
    );

    test('counts tasks and milestones together, cancelled tasks left out', () {
      final v = projectProgress(
        base,
        [task('completed'), task('cancelled'), task('in_progress')],
        [milestone(true)],
      );
      // 2 of 3 counted (completed task, achieved milestone / 2 tasks + 1 milestone)
      expect(v, 67);
    });

    test('is 100 only once completed', () {
      const done = ProjectModel(
        id: 'p',
        choirId: 'c',
        title: 'T',
        status: ProjectStatus.completed,
      );
      expect(projectProgress(done, []), 100);
      expect(projectProgress(base, [task('completed')]), 100);
      expect(
        projectProgress(base, [task('completed'), task('in_progress')]),
        50,
      );
    });
  });

  group('money', () {
    test('adds only what was not voided, in one currency', () {
      final m = projectMoney(
        funding: [
          funding(100000),
          funding(50000, voided: true),
          funding(20000),
        ],
        expenses: [expense(30000), expense(99999, voided: true)],
        budget: 200000,
      );
      expect(m.received, 120000);
      expect(m.spent, 30000);
      expect(m.remaining, 90000);
      expect(m.used, 15);
    });

    test('no budget gives no utilisation, not zero', () {
      expect(projectMoney(funding: [], expenses: []).used, isNull);
    });

    test('the budget summary ignores voided expenses too', () {
      final s = BudgetSummary.from(1000, [
        expense(100),
        expense(900, voided: true),
      ]);
      expect(s.spent, 100);
    });

    test('money is always shown with its currency', () {
      expect(formatMoney(1500000, 'TZS'), 'TZS 1,500,000');
      expect(formatMoney(1500.5, 'USD'), 'USD 1,500.50');
    });

    test('fundraising progress is null with no target', () {
      expect(fundraisingPercent(null, 50), isNull);
      expect(fundraisingPercent(200, 50), 25);
      expect(fundraisingPercent(100, 150), 150);
    });

    test('currencies stay on separate lines in the summary', () {
      final s = ProjectSummary.fromJson({
        'total': 3,
        'money': [
          {'currency': 'TZS', 'budget': 1000, 'received': 600, 'spent': 200},
          {'currency': 'USD', 'budget': 50, 'received': 10, 'spent': 20},
        ],
      });
      expect(s.money, hasLength(2));
      expect(s.money![0].remaining, 400);
      expect(s.money![1].remaining, -10);
      expect(s.money![0].utilization, 20);
    });

    test('people who may not see money get none, not zeros', () {
      expect(
        ProjectSummary.fromJson({'total': 2, 'money': null}).money,
        isNull,
      );
    });
  });

  group('form', () {
    test('title, currency, amounts and dates are checked', () {
      String? p({
        String title = 'Choir uniforms',
        String currency = 'TZS',
        String budget = '',
        String target = '',
        DateTime? starts,
        DateTime? ends,
      }) => projectFormProblem(
        title: title,
        currency: currency,
        budgetText: budget,
        targetText: target,
        starts: starts,
        ends: ends,
      );
      expect(p(), isNull);
      expect(p(title: '  '), 'pjTitleRequired');
      expect(p(currency: ''), 'pjCurrencyRequired');
      expect(p(budget: 'abc'), 'pjBudgetInvalid');
      expect(p(budget: '-5'), 'pjBudgetInvalid');
      expect(p(budget: '1,500,000'), isNull);
      expect(p(target: '0'), 'pjTargetInvalid');
      expect(
        p(starts: DateTime(2026, 5, 2), ends: DateTime(2026, 5, 1)),
        'pjEndBeforeStart',
      );
      expect(
        p(starts: DateTime(2026, 5, 1), ends: DateTime(2026, 5, 1)),
        isNull,
      );
    });
  });

  test('a query changes one thing and keeps the rest', () {
    const q = ProjectQuery(text: 'drum', status: 'active', page: 2);
    expect(q.copyWith(area: 'musical').status, 'active');
    expect(q.copyWith(status: null).status, isNull);
    expect(q.filtered, isTrue);
    expect(const ProjectQuery().filtered, isFalse);
    expect(const ProjectQuery(attention: true).filtered, isTrue);
  });

  test(
    'statuses read the database words, the old planned counts as approved',
    () {
      expect(
        ProjectStatus.fromValue('under_review'),
        ProjectStatus.underReview,
      );
      expect(ProjectStatus.fromValue('on_hold'), ProjectStatus.onHold);
      expect(ProjectStatus.planned.isApproved, isTrue);
      expect(ProjectStatus.submitted.isProposal, isTrue);
      expect(ProjectStatus.active.canRecordMoney, isTrue);
      expect(ProjectStatus.draft.canRecordMoney, isFalse);
      expect(ProjectStatus.completed.canRecordMoney, isFalse);
    },
  );

  group('export', () {
    final projects = [
      ProjectModel.fromJson({
        'id': 'p',
        'choir_id': 'c',
        'code': 'PRJ-001',
        'title': 'Uniforms',
        'status': 'active',
        'area': 'other',
        'currency': 'USD',
        'budget': 500,
        'received': 300,
        'spent': 120,
        'progress': 40,
        'coordinator': 'Ann',
      }),
    ];
    List<String> flat(bool money) => projectExportSections(
      projects: projects,
      choirName: 'Choir',
      query: const ProjectQuery(status: 'active', currency: 'USD'),
      totals: const [
        CurrencyMoney(currency: 'USD', budget: 500, received: 300, spent: 120),
      ],
      withMoney: money,
      t: (k) => k,
      date: (d) => 'D',
      exportedBy: 'Me',
      exportedAt: DateTime(2026, 12, 3),
    ).expand((s) => [...s.headers, ...s.rows.expand((r) => r)]).toList();

    test('money appears with its currency, only for people who may see it', () {
      final withMoney = flat(true);
      expect(withMoney, contains('USD 500'));
      expect(withMoney, contains('USD 300'));
      expect(withMoney, contains('pjRemainingFunds'));
      final without = flat(false);
      expect(without, isNot(contains('USD 500')));
      expect(without, isNot(contains('pjApprovedBudget')));
      expect(without, isNot(contains('pjRemainingFunds')));
      expect(without, contains('Uniforms'));
    });

    test('names the filters used', () {
      expect(flat(true), contains('pjStatus_active'));
    });
  });
}
