import '../models/models.dart';
import 'treasurer_report_sheet.dart';

enum ProjectSort { name, created, start, end, status, progress }

extension ProjectSortValue on ProjectSort {
  String get value => name;
}

/// What to look for in a choir's projects. All of it is sent to the database.
class ProjectQuery {
  const ProjectQuery({
    this.status,
    this.area,
    this.coordinatorId,
    this.currency,
    this.from,
    this.to,
    this.text = '',
    this.attention = false,
    this.sort = ProjectSort.created,
    this.descending = true,
    this.page = 0,
    this.pageSize = 20,
  });

  /// A stored status, or 'proposed' (draft, submitted, under review) or
  /// 'approved' (approved and the old "planned"); null for all.
  final String? status;
  final String? area;
  final String? coordinatorId;
  final String? currency;

  /// Projects that start from [from] to [to].
  final DateTime? from;
  final DateTime? to;
  final String text;
  final bool attention;
  final ProjectSort sort;
  final bool descending;
  final int page;
  final int pageSize;

  bool get filtered =>
      status != null ||
      area != null ||
      coordinatorId != null ||
      currency != null ||
      from != null ||
      to != null ||
      attention ||
      text.trim().isNotEmpty;

  ProjectQuery copyWith({
    Object? status = _keep,
    Object? area = _keep,
    Object? coordinatorId = _keep,
    Object? currency = _keep,
    Object? from = _keep,
    Object? to = _keep,
    String? text,
    bool? attention,
    ProjectSort? sort,
    bool? descending,
    int? page,
    int? pageSize,
  }) => ProjectQuery(
    status: identical(status, _keep) ? this.status : status as String?,
    area: identical(area, _keep) ? this.area : area as String?,
    coordinatorId: identical(coordinatorId, _keep)
        ? this.coordinatorId
        : coordinatorId as String?,
    currency: identical(currency, _keep) ? this.currency : currency as String?,
    from: identical(from, _keep) ? this.from : from as DateTime?,
    to: identical(to, _keep) ? this.to : to as DateTime?,
    text: text ?? this.text,
    attention: attention ?? this.attention,
    sort: sort ?? this.sort,
    descending: descending ?? this.descending,
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
  );

  static const _keep = Object();
}

/// One currency's money across the choir's projects. Different currencies are
/// never added together: each has its own line.
class CurrencyMoney {
  const CurrencyMoney({
    required this.currency,
    required this.budget,
    required this.received,
    required this.spent,
  });

  factory CurrencyMoney.fromJson(Map<String, dynamic> j) => CurrencyMoney(
    currency: '${j['currency']}',
    budget: (j['budget'] as num?)?.toDouble() ?? 0,
    received: (j['received'] as num?)?.toDouble() ?? 0,
    spent: (j['spent'] as num?)?.toDouble() ?? 0,
  );

  final String currency;

  /// Approved budgets.
  final double budget;
  final double received;
  final double spent;

  /// Funds received less what has been spent.
  double get remaining => received - spent;

  /// Spending against the approved budget; null when there is no budget.
  double? get utilization => budget <= 0 ? null : spent / budget * 100;
}

/// The cards. A null count could not be read; it is never shown as zero.
/// [money] is null for people who may not see money.
class ProjectSummary {
  const ProjectSummary({
    this.total,
    this.proposed,
    this.approved,
    this.active,
    this.onHold,
    this.completed,
    this.cancelled,
    this.rejected,
    this.attention,
    this.money,
  });

  factory ProjectSummary.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : null;
    return ProjectSummary(
      total: n(j['total']),
      proposed: n(j['proposed']),
      approved: n(j['approved']),
      active: n(j['active']),
      onHold: n(j['on_hold']),
      completed: n(j['completed']),
      cancelled: n(j['cancelled']),
      rejected: n(j['rejected']),
      attention: n(j['attention']),
      money: j['money'] is List
          ? [
              for (final m in j['money'] as List)
                CurrencyMoney.fromJson(Map<String, dynamic>.from(m as Map)),
            ]
          : null,
    );
  }

  final int? total;
  final int? proposed;
  final int? approved;
  final int? active;
  final int? onHold;
  final int? completed;
  final int? cancelled;
  final int? rejected;
  final int? attention;
  final List<CurrencyMoney>? money;
}

class ProjectPage {
  const ProjectPage({required this.rows, required this.total});

  factory ProjectPage.fromJson(Map<String, dynamic> j) => ProjectPage(
    rows: [
      for (final r in (j['rows'] as List? ?? const []))
        ProjectModel.fromJson(Map<String, dynamic>.from(r as Map)),
    ],
    total: (j['total'] as num?)?.toInt() ?? 0,
  );

  final List<ProjectModel> rows;
  final int total;
  int pages(int size) => total == 0 ? 1 : (total + size - 1) ~/ size;
}

/// One entry of a project's history.
class ProjectChange {
  const ProjectChange({
    required this.field,
    required this.at,
    this.oldValue,
    this.newValue,
    this.note,
    this.by,
  });

  final String field;
  final DateTime at;
  final String? oldValue;
  final String? newValue;
  final String? note;
  final String? by;
}

/// The steps a person may take on a project.
enum ProjectAction {
  edit,
  submit,
  review,
  approve,
  reject,
  start,
  hold,
  resume,
  cancel,
  complete,
}

/// Which steps to offer for a project in [status]. The database refuses any
/// that are not allowed; this only decides what to show.
///
///  * [manager]: runs projects. [approver]: oversees them (admin, treasurer,
///    board). [coordinator]: is the project's coordinator. [proposer]: made
///    or submitted the proposal. [platformAdmin]: a platform admin.
///  * Nobody reviews or decides their own proposal (a platform admin may
///    decide).
Set<ProjectAction> projectActionsFor(
  ProjectStatus status, {
  required bool manager,
  required bool approver,
  required bool coordinator,
  required bool proposer,
  bool platformAdmin = false,
}) {
  final out = <ProjectAction>{};
  final closed =
      status == ProjectStatus.completed || status == ProjectStatus.cancelled;
  if (manager && !closed) out.add(ProjectAction.edit);
  if ((status == ProjectStatus.draft || status == ProjectStatus.rejected) &&
      (manager || proposer)) {
    out.add(ProjectAction.submit);
  }
  if (status == ProjectStatus.submitted && approver && !proposer) {
    out.add(ProjectAction.review);
  }
  if ((status == ProjectStatus.submitted ||
          status == ProjectStatus.underReview) &&
      approver &&
      (!proposer || platformAdmin)) {
    out
      ..add(ProjectAction.approve)
      ..add(ProjectAction.reject);
  }
  if (status.isApproved && (manager || coordinator))
    out.add(ProjectAction.start);
  if (status == ProjectStatus.active && (manager || coordinator)) {
    out
      ..add(ProjectAction.hold)
      ..add(ProjectAction.complete);
  }
  if (status == ProjectStatus.onHold && (manager || coordinator)) {
    out
      ..add(ProjectAction.resume)
      ..add(ProjectAction.complete);
  }
  if (manager && !closed && status != ProjectStatus.rejected) {
    out.add(ProjectAction.cancel);
  }
  return out;
}

/// What stops a project being completed: tasks not completed or cancelled,
/// and milestones not achieved.
({int tasks, int milestones}) closureBlockers(
  List<ProjectTask> tasks,
  List<ProjectMilestone> milestones,
) => (
  tasks: tasks.where((t) => t.state != 'completed' && !t.isCancelled).length,
  milestones: milestones.where((m) => !m.achieved).length,
);

/// Fundraising progress, 0 to 100 and above when passed; null with no target.
double? fundraisingPercent(double? target, double raised) =>
    target == null || target <= 0 ? null : raised / target * 100;

/// Totals of one project's records by what they are in: funds received and
/// spent, voided records left out. Currency is the project's, so the figures
/// are all in one currency.
({double received, double spent, double remaining, double? used}) projectMoney({
  required Iterable<ProjectFunding> funding,
  required Iterable<ProjectExpense> expenses,
  double? budget,
}) {
  final received = funding
      .where((f) => !f.isVoided)
      .fold<double>(0, (a, f) => a + f.amount);
  final spent = expenses
      .where((e) => !e.isVoided)
      .fold<double>(0, (a, e) => a + e.amount);
  return (
    received: received,
    spent: spent,
    remaining: received - spent,
    used: budget == null || budget <= 0 ? null : spent / budget * 100,
  );
}

/// Validates the project form. Returns the translation key of the first
/// problem, or null when it is fine.
String? projectFormProblem({
  required String title,
  required String currency,
  required String budgetText,
  required String targetText,
  DateTime? starts,
  DateTime? ends,
}) {
  if (title.trim().isEmpty) return 'pjTitleRequired';
  if (currency.trim().isEmpty) return 'pjCurrencyRequired';
  final budget = budgetText.trim().replaceAll(',', '');
  if (budget.isNotEmpty) {
    final b = double.tryParse(budget);
    if (b == null || b < 0) return 'pjBudgetInvalid';
  }
  final target = targetText.trim().replaceAll(',', '');
  if (target.isNotEmpty) {
    final t = double.tryParse(target);
    if (t == null || t <= 0) return 'pjTargetInvalid';
  }
  if (starts != null && ends != null && ends.isBefore(starts)) {
    return 'pjEndBeforeStart';
  }
  return null;
}

String _num(double v) {
  final fixed = v.toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return parts[1] == '00' ? whole : '$whole.${parts[1]}';
}

/// "TZS 1,500,000": the amount always with its own currency.
String formatMoney(double amount, String currency) =>
    '$currency ${_num(amount)}';

/// Tables for an export: the choir, filters and per-currency totals first, then
/// one row per project. Money columns are included only when [withMoney] is
/// true, and each amount names its own currency.
List<ReportSection> projectExportSections({
  required List<ProjectModel> projects,
  required String choirName,
  required ProjectQuery query,
  required List<CurrencyMoney>? totals,
  required bool withMoney,
  required String Function(String key) t,
  required String Function(DateTime) date,
  required String exportedBy,
  required DateTime exportedAt,
}) {
  final filters = <List<String>>[
    [t('mdExportChoir'), choirName],
    if (query.status != null) [t('evStatus'), t('pjStatus_${query.status}')],
    if (query.area != null) [t('pjArea'), t('pjArea_${query.area}')],
    if (query.currency != null) [t('pjCurrency'), query.currency!],
    if (query.from != null) [t('evFrom'), date(query.from!)],
    if (query.to != null) [t('evTo'), date(query.to!)],
    if (query.text.trim().isNotEmpty) [t('mdSearch'), query.text.trim()],
    [t('pjExportCount'), '${projects.length}'],
    [t('mdExportedBy'), exportedBy],
    [t('mdExportedAt'), date(exportedAt)],
  ];
  return [
    ReportSection(
      title: t('atExportDetails'),
      headers: [t('mdExportItem'), t('mdExportValue')],
      rows: filters,
    ),
    if (withMoney && totals != null)
      ReportSection(
        title: t('pjMoneyByCurrency'),
        headers: [
          t('pjCurrency'),
          t('pjApprovedBudget'),
          t('pjReceived'),
          t('pjSpentLabel'),
          t('pjRemainingFunds'),
        ],
        rows: [
          for (final m in totals)
            [
              m.currency,
              _num(m.budget),
              _num(m.received),
              _num(m.spent),
              _num(m.remaining),
            ],
        ],
      ),
    ReportSection(
      title: t('pjProjects'),
      headers: [
        t('pjCode'),
        t('pjName'),
        t('evStatus'),
        t('pjArea'),
        t('pjCoordinator'),
        t('pjStarts'),
        t('pjEnds'),
        t('pjProgress'),
        if (withMoney) t('pjApprovedBudget'),
        if (withMoney) t('pjReceived'),
        if (withMoney) t('pjSpentLabel'),
      ],
      rows: [
        for (final p in projects)
          [
            p.code ?? '',
            p.title,
            t('pjStatus_${p.status.value}'),
            t('pjArea_${p.area}'),
            p.coordinator ?? '',
            p.startsOn == null ? '' : date(p.startsOn!),
            p.endsOn == null ? '' : date(p.endsOn!),
            '${p.progress ?? p.manualProgress}%',
            if (withMoney) ...[
              p.budget == null ? '' : formatMoney(p.budget!, p.currency),
              p.received == null ? '' : formatMoney(p.received!, p.currency),
              p.spent == null ? '' : formatMoney(p.spent!, p.currency),
            ],
          ],
      ],
    ),
  ];
}
