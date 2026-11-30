enum ProjectStatus {
  planned,
  active,
  onHold('on_hold'),
  completed,
  cancelled;

  const ProjectStatus([String? value]) : _value = value;

  final String? _value;

  /// The value stored in the database.
  String get value => _value ?? name;

  static ProjectStatus fromValue(Object? value) => values.firstWhere(
    (s) => s.value == value,
    orElse: () => ProjectStatus.planned,
  );
}

/// What a project is about, following the committee's annual plan.
const projectAreas = [
  'spiritual',
  'musical',
  'welfare',
  'financial',
  'mission',
  'digital',
  'social',
  'other',
];

class ProjectModel {
  const ProjectModel({
    required this.id,
    required this.choirId,
    required this.title,
    this.objective = '',
    this.expectedResults = '',
    this.area = 'other',
    this.responsibleId,
    this.budget,
    this.currency = 'TZS',
    this.startsOn,
    this.endsOn,
    this.status = ProjectStatus.planned,
    this.manualProgress = 0,
    this.isPublic = true,
    this.finalReport,
    this.createdBy,
  });

  factory ProjectModel.fromJson(Map<String, dynamic> json) => ProjectModel(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    title: (json['title'] ?? '') as String,
    objective: (json['objective'] ?? '') as String,
    expectedResults: (json['expected_results'] ?? '') as String,
    area: (json['area'] ?? 'other') as String,
    responsibleId: json['responsible_id'] as String?,
    // The members' view leaves the budget out.
    budget: (json['budget'] as num?)?.toDouble(),
    currency: (json['currency'] ?? 'TZS') as String,
    startsOn: _date(json['starts_on']),
    endsOn: _date(json['ends_on']),
    status: ProjectStatus.fromValue(json['status']),
    manualProgress: (json['manual_progress'] ?? 0) as int,
    isPublic: (json['is_public'] ?? true) as bool,
    finalReport: json['final_report'] as String?,
    createdBy: json['created_by'] as String?,
  );

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.tryParse(value as String);

  final String id;
  final String choirId;
  final String title;
  final String objective;
  final String expectedResults;
  final String area;
  final String? responsibleId;

  /// Null when the person reading it may not see budgets.
  final double? budget;
  final String currency;
  final DateTime? startsOn;
  final DateTime? endsOn;
  final ProjectStatus status;
  final int manualProgress;
  final bool isPublic;
  final String? finalReport;
  final String? createdBy;

  bool get isClosed =>
      status == ProjectStatus.completed || status == ProjectStatus.cancelled;

  /// Past its end date and not finished.
  bool isLate(DateTime now) =>
      !isClosed &&
      endsOn != null &&
      now.isAfter(endsOn!.add(const Duration(days: 1)));
}

class ProjectTask {
  const ProjectTask({
    required this.id,
    required this.projectId,
    required this.title,
    this.assigneeId,
    this.dueOn,
    this.done = false,
  });

  factory ProjectTask.fromJson(Map<String, dynamic> json) => ProjectTask(
    id: (json['id'] ?? '') as String,
    projectId: (json['project_id'] ?? '') as String,
    title: (json['title'] ?? '') as String,
    assigneeId: json['assignee_id'] as String?,
    dueOn: json['due_on'] == null
        ? null
        : DateTime.tryParse(json['due_on'] as String),
    done: (json['done'] ?? false) as bool,
  );

  final String id;
  final String projectId;
  final String title;
  final String? assigneeId;
  final DateTime? dueOn;
  final bool done;

  bool isOverdue(DateTime now) =>
      !done &&
      dueOn != null &&
      now.isAfter(dueOn!.add(const Duration(days: 1)));
}

class ProjectExpense {
  const ProjectExpense({
    required this.id,
    required this.projectId,
    required this.description,
    required this.amount,
    required this.spentOn,
  });

  factory ProjectExpense.fromJson(Map<String, dynamic> json) => ProjectExpense(
    id: (json['id'] ?? '') as String,
    projectId: (json['project_id'] ?? '') as String,
    description: (json['description'] ?? '') as String,
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    spentOn:
        DateTime.tryParse((json['spent_on'] ?? '') as String) ?? DateTime.now(),
  );

  final String id;
  final String projectId;
  final String description;
  final double amount;
  final DateTime spentOn;
}
