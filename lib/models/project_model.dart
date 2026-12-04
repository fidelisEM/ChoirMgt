enum ProjectStatus {
  draft,
  submitted,
  underReview('under_review'),
  approved,
  rejected,

  /// Projects made before the approval steps existed: approved, not started.
  planned,
  active,
  onHold('on_hold'),
  completed,
  cancelled;

  const ProjectStatus([String? value]) : _value = value;

  /// Money may be recorded while a project is approved, running or paused.
  bool get canRecordMoney =>
      isApproved ||
      this == ProjectStatus.active ||
      this == ProjectStatus.onHold;

  /// Approved and waiting to start (the old "planned" counts too).
  bool get isApproved =>
      this == ProjectStatus.approved || this == ProjectStatus.planned;

  /// Still being proposed: not yet decided.
  bool get isProposal =>
      this == ProjectStatus.draft ||
      this == ProjectStatus.submitted ||
      this == ProjectStatus.underReview;

  final String? _value;

  /// The value stored in the database.
  String get value => _value ?? name;

  static ProjectStatus fromValue(Object? value) => values.firstWhere(
    (s) => s.value == value,
    orElse: () => ProjectStatus.draft,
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
    this.status = ProjectStatus.draft,
    this.manualProgress = 0,
    this.isPublic = true,
    this.finalReport,
    this.createdBy,
    this.code,
    this.priority = 'normal',
    this.location = '',
    this.fundraisingTarget,
    this.coordinator,
    this.submittedAt,
    this.decisionNote,
    this.reviewedAt,
    this.completedAt,
    this.cancelledReason,
    this.tasksTotal,
    this.tasksDone,
    this.overdueTasks,
    this.milestonesTotal,
    this.milestonesDone,
    this.progress,
    this.received,
    this.spent,
    this.attention = false,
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
    code: json['code'] as String?,
    priority: (json['priority'] ?? 'normal') as String,
    location: (json['location'] ?? '') as String,
    fundraisingTarget: (json['fundraising_target'] as num?)?.toDouble(),
    coordinator: json['coordinator'] as String?,
    submittedAt: _stamp(json['submitted_at']),
    decisionNote: json['decision_note'] as String?,
    reviewedAt: _stamp(json['reviewed_at']),
    completedAt: _stamp(json['completed_at']),
    cancelledReason: json['cancelled_reason'] as String?,
    tasksTotal: (json['tasks_total'] as num?)?.toInt(),
    tasksDone: (json['tasks_done'] as num?)?.toInt(),
    overdueTasks: (json['overdue_tasks'] as num?)?.toInt(),
    milestonesTotal: (json['milestones_total'] as num?)?.toInt(),
    milestonesDone: (json['milestones_done'] as num?)?.toInt(),
    progress: (json['progress'] as num?)?.toInt(),
    received: (json['received'] as num?)?.toDouble(),
    spent: (json['spent'] as num?)?.toDouble(),
    attention: json['attention'] == true,
  );

  static DateTime? _stamp(Object? value) =>
      value == null ? null : DateTime.tryParse('$value')?.toLocal();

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

  /// The project number, such as PRJ-003.
  final String? code;
  final String priority;
  final String location;
  final double? fundraisingTarget;

  /// The coordinator's name, when read through the list.
  final String? coordinator;
  final DateTime? submittedAt;
  final String? decisionNote;
  final DateTime? reviewedAt;
  final DateTime? completedAt;
  final String? cancelledReason;

  /// Counts worked out by the database; null when read another way.
  final int? tasksTotal;
  final int? tasksDone;
  final int? overdueTasks;
  final int? milestonesTotal;
  final int? milestonesDone;
  final int? progress;

  /// Funds received and spent (voided records left out), in [currency]. Null
  /// for people who may not see money.
  final double? received;
  final double? spent;
  final bool attention;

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
    this.status,
    this.description,
    this.priority = 'normal',
    this.notes,
    this.startOn,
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
    status: json['status'] as String?,
    description: json['description'] as String?,
    priority: (json['priority'] ?? 'normal') as String,
    notes: json['notes'] as String?,
    startOn: json['start_on'] == null
        ? null
        : DateTime.tryParse(json['start_on'] as String),
  );

  final String id;
  final String projectId;
  final String title;
  final String? assigneeId;
  final DateTime? dueOn;
  final bool done;

  /// not_started, in_progress, completed, blocked or cancelled.
  final String? status;
  final String? description;
  final String priority;
  final String? notes;
  final DateTime? startOn;

  String get state => status ?? (done ? 'completed' : 'not_started');
  bool get isCancelled => state == 'cancelled';

  bool isOverdue(DateTime now) =>
      !done &&
      !isCancelled &&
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
    this.category,
    this.paidTo,
    this.paymentMethod,
    this.reference,
    this.voidedAt,
    this.voidReason,
  });

  factory ProjectExpense.fromJson(Map<String, dynamic> json) => ProjectExpense(
    id: (json['id'] ?? '') as String,
    projectId: (json['project_id'] ?? '') as String,
    description: (json['description'] ?? '') as String,
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    spentOn:
        DateTime.tryParse((json['spent_on'] ?? '') as String) ?? DateTime.now(),
    category: json['category'] as String?,
    paidTo: json['paid_to'] as String?,
    paymentMethod: json['payment_method'] as String?,
    reference: json['reference'] as String?,
    voidedAt: json['voided_at'] == null
        ? null
        : DateTime.tryParse('${json['voided_at']}')?.toLocal(),
    voidReason: json['void_reason'] as String?,
  );

  final String id;
  final String projectId;
  final String description;
  final double amount;
  final DateTime spentOn;
  final String? category;
  final String? paidTo;
  final String? paymentMethod;
  final String? reference;
  final DateTime? voidedAt;
  final String? voidReason;

  bool get isVoided => voidedAt != null;
}

/// Funds received for a project, in the project's own currency.
class ProjectFunding {
  const ProjectFunding({
    required this.id,
    required this.projectId,
    required this.amount,
    required this.currency,
    required this.receivedOn,
    this.source = '',
    this.contributor,
    this.reference,
    this.notes,
    this.voidedAt,
    this.voidReason,
  });

  factory ProjectFunding.fromJson(Map<String, dynamic> json) => ProjectFunding(
    id: '${json['id']}',
    projectId: '${json['project_id']}',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    currency: '${json['currency'] ?? ''}',
    receivedOn:
        DateTime.tryParse('${json['received_on'] ?? ''}') ?? DateTime.now(),
    source: '${json['source'] ?? ''}',
    contributor: json['contributor'] as String?,
    reference: json['reference'] as String?,
    notes: json['notes'] as String?,
    voidedAt: json['voided_at'] == null
        ? null
        : DateTime.tryParse('${json['voided_at']}')?.toLocal(),
    voidReason: json['void_reason'] as String?,
  );

  final String id;
  final String projectId;
  final double amount;
  final String currency;
  final DateTime receivedOn;
  final String source;
  final String? contributor;
  final String? reference;
  final String? notes;
  final DateTime? voidedAt;
  final String? voidReason;

  bool get isVoided => voidedAt != null;
}

class ProjectMilestone {
  const ProjectMilestone({
    required this.id,
    required this.projectId,
    required this.title,
    this.description,
    this.targetOn,
    this.responsibleId,
    this.achieved = false,
  });

  factory ProjectMilestone.fromJson(Map<String, dynamic> json) =>
      ProjectMilestone(
        id: '${json['id']}',
        projectId: '${json['project_id']}',
        title: '${json['title'] ?? ''}',
        description: json['description'] as String?,
        targetOn: json['target_on'] == null
            ? null
            : DateTime.tryParse('${json['target_on']}'),
        responsibleId: json['responsible_id'] as String?,
        achieved: json['achieved'] == true,
      );

  final String id;
  final String projectId;
  final String title;
  final String? description;
  final DateTime? targetOn;
  final String? responsibleId;
  final bool achieved;

  bool isLate(DateTime now) =>
      !achieved &&
      targetOn != null &&
      now.isAfter(targetOn!.add(const Duration(days: 1)));
}

class ProjectUpdate {
  const ProjectUpdate({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    this.progressSummary,
    this.challenges,
    this.nextSteps,
    this.by,
  });

  factory ProjectUpdate.fromJson(Map<String, dynamic> json) => ProjectUpdate(
    id: '${json['id']}',
    title: '${json['title'] ?? ''}',
    body: '${json['body'] ?? ''}',
    at: DateTime.tryParse('${json['created_at']}')?.toLocal() ?? DateTime.now(),
    progressSummary: json['progress_summary'] as String?,
    challenges: json['challenges'] as String?,
    nextSteps: json['next_steps'] as String?,
    by: json['author'] as String?,
  );

  final String id;
  final String title;
  final String body;
  final DateTime at;
  final String? progressSummary;
  final String? challenges;
  final String? nextSteps;
  final String? by;
}
