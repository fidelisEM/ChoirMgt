import '../models/models.dart';

/// How far along a project is: the share of its tasks that are done, or the
/// figure the committee entered when there are no tasks. A completed project
/// is always 100.
int projectProgress(ProjectModel project, List<ProjectTask> tasks) {
  if (project.status == ProjectStatus.completed) return 100;
  if (tasks.isEmpty) return project.manualProgress.clamp(0, 100);
  return (tasks.where((t) => t.done).length / tasks.length * 100).round();
}

/// Budget against spending.
class BudgetSummary {
  const BudgetSummary({required this.budget, required this.spent});

  factory BudgetSummary.from(double budget, List<ProjectExpense> expenses) =>
      BudgetSummary(
        budget: budget,
        spent: expenses.fold(0.0, (sum, e) => sum + e.amount),
      );

  final double budget;
  final double spent;

  double get remaining => budget - spent;

  /// Share of the budget used, 0 to 100 and above when overspent.
  double get usedPercent =>
      budget <= 0 ? (spent > 0 ? 100 : 0) : spent / budget * 100;

  bool get overspent => spent > budget;
}

/// Figures for the committee's and the board's dashboard.
class ProjectsOverview {
  const ProjectsOverview({
    required this.active,
    required this.completed,
    required this.late,
    required this.overdueTasks,
  });

  factory ProjectsOverview.from(
    List<ProjectModel> projects,
    List<ProjectTask> tasks,
    DateTime now,
  ) => ProjectsOverview(
    active: projects.where((p) => p.status == ProjectStatus.active).length,
    completed: projects
        .where((p) => p.status == ProjectStatus.completed)
        .length,
    late: projects.where((p) => p.isLate(now)).length,
    overdueTasks: tasks.where((t) => t.isOverdue(now)).length,
  );

  final int active;
  final int completed;
  final int late;
  final int overdueTasks;
}
