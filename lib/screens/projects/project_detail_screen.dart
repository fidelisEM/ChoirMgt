import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/member_service.dart';
import '../../services/project_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/helpers.dart';
import '../../utils/member_summaries.dart';
import '../../utils/project_helpers.dart';
import '../../widgets/page_column.dart';
import 'project_form_screen.dart';
import 'projects_screen.dart';
import '../../widgets/ui_kit.dart';

/// One project: where it stands, its tasks, money and volunteers.
class ProjectDetailScreen extends StatefulWidget {
  const ProjectDetailScreen({super.key, required this.project});

  final ProjectModel project;

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  final _service = ProjectService();
  late ProjectModel _project = widget.project;
  List<ProjectTask> _tasks = [];
  List<ProjectExpense> _expenses = [];
  List<Map<String, dynamic>> _volunteers = [];
  Map<String, String> _people = {};
  bool _isVolunteer = false;
  bool _loading = true;

  String get _userId => context.read<AuthController>().currentUser?.id ?? '';

  bool get _canManage => context.read<MyChoirPermissions>().can(
    ChoirPermission.manageProjects,
    _project.choirId,
  );

  bool get _canSeeMoney =>
      _canManage ||
      context.read<MyChoirPermissions>().can(
        ChoirPermission.overseeProjects,
        _project.choirId,
      );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final leader = _canSeeMoney;
    final projects = await _service.projects(_project.choirId, leader: leader);
    final fresh = projects.where((p) => p.id == _project.id).firstOrNull;
    final tasks = leader || fresh != null
        ? await _service.tasks(_project.id)
        : <ProjectTask>[];
    final expenses = leader
        ? await _service.expenses(_project.id)
        : <ProjectExpense>[];
    final volunteers = leader
        ? await _service.volunteers(_project.id)
        : <Map<String, dynamic>>[];
    final volunteer = await _service.isVolunteer(_project.id, _userId);
    final members = await MemberService().getChoirMembersWithUserInfo(
      _project.choirId,
    );
    if (!mounted) return;
    setState(() {
      if (fresh != null) _project = fresh;
      _tasks = tasks;
      _expenses = expenses;
      _volunteers = volunteers;
      _isVolunteer = volunteer;
      _people = {
        for (final m in members)
          if (((m['user_id'] ?? '') as String).isNotEmpty)
            m['user_id'] as String:
                (((m['users'] as Map?)?['full_name'] ?? '') as String).isEmpty
                ? (((m['users'] as Map?)?['email'] ?? '') as String)
                : ((m['users'] as Map)['full_name'] as String),
      };
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            ProjectFormScreen(choirId: _project.choirId, project: _project),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('pjDelete')),
        content: Text(context.tr('pjDeleteConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('pjDelete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await _service.delete(_project.id);
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  Future<void> _toggleVolunteer() async {
    final ok = await _service.setVolunteer(_project.id, _userId, !_isVolunteer);
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccessSnackbar(
        _isVolunteer ? context.tr('pjSteppedBack') : context.tr('pjThankYou'),
      );
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
    await _load();
  }

  Future<void> _addTask() async {
    final title = TextEditingController();
    String? assignee;
    DateTime? due;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(context.tr('pjAddTask')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: context.tr('pjTaskTitle'),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: assignee,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.tr('pjAssignee'),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(context.tr('pjNobody')),
                  ),
                  for (final e in _people.entries)
                    DropdownMenuItem<String?>(
                      value: e.key,
                      child: Text(e.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => assignee = v),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setState(() => due = d);
                },
                child: InputDecorator(
                  decoration: InputDecoration(labelText: context.tr('pjDue')),
                  child: Text(
                    due == null ? '—' : DateFormat('d MMM yyyy').format(due!),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('evSave')),
            ),
          ],
        ),
      ),
    );
    final text = title.text;
    title.dispose();
    if (ok != true || text.trim().isEmpty) return;
    await _service.addTask(
      projectId: _project.id,
      title: text,
      assigneeId: assignee,
      dueOn: due,
    );
    if (mounted) await _load();
  }

  Future<void> _addExpense() async {
    final description = TextEditingController();
    final amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('pjAddExpense')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: description,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.tr('evDescription'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.tr('pjAmount'),
                prefixText: '${_project.currency} ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('evSave')),
          ),
        ],
      ),
    );
    final text = description.text;
    final value = double.tryParse(amount.text.replaceAll(',', '').trim());
    description.dispose();
    amount.dispose();
    if (ok != true || text.trim().isEmpty || value == null || value <= 0) {
      return;
    }
    await _service.addExpense(
      projectId: _project.id,
      description: text,
      amount: value,
      recordedBy: _userId,
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final color = projectStatusColor(_project.status);
    // _tasks is every task for a leader, but row-level security limits a
    // plain member to only the tasks assigned to them - using that partial
    // list here would show their own completion rate as the whole
    // project's, disagreeing with the percentage the project list shows.
    final progress = projectProgress(_project, _canSeeMoney ? _tasks : []);
    final budget = _project.budget == null
        ? null
        : BudgetSummary.from(_project.budget!, _expenses);
    final canVolunteer =
        _project.isPublic &&
        (_project.status == ProjectStatus.planned ||
            _project.status == ProjectStatus.active);

    return Scaffold(
      appBar: AppBar(
        title: Text(_project.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_canManage && !_loading)
            PopupMenuButton<String>(
              onSelected: (v) => v == 'edit' ? _edit() : _delete(),
              itemBuilder: (context) => [
                PopupMenuItem(value: 'edit', child: Text(context.tr('pjEdit'))),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(context.tr('pjDelete')),
                ),
              ],
            ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      HeroHeader(
                        icon: Icons.assignment_rounded,
                        title: _project.title,
                        subtitle:
                            '${context.tr('pjStatus_${_project.status.value}')}  ·  ${context.tr('pjArea_${_project.area}')}',
                        colors: [color, color.withValues(alpha: 0.7)],
                        stats: [
                          HeroStat('$progress%', context.tr('pjProgress')),
                          HeroStat(
                            '${_tasks.where((t) => t.done).length}/${_tasks.length}',
                            context.tr('pjTasks'),
                          ),
                          if (budget != null)
                            HeroStat(
                              '${budget.usedPercent.round()}%',
                              context.tr('pjSpent'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _Card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${context.tr('pjStatus_${_project.status.value}')}  ·  ${context.tr('pjArea_${_project.area}')}',
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: progress / 100,
                                      minHeight: 10,
                                      color: color,
                                      backgroundColor: AppColors.gray400
                                          .withValues(alpha: 0.2),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '$progress%',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (_project.responsibleId != null)
                              _Line(
                                context.tr('pjResponsible'),
                                _people[_project.responsibleId] ?? '—',
                              ),
                            if (_project.startsOn != null)
                              _Line(
                                context.tr('pjStarts'),
                                DateFormat(
                                  'd MMM yyyy',
                                ).format(_project.startsOn!),
                              ),
                            if (_project.endsOn != null)
                              _Line(
                                context.tr('pjEnds'),
                                DateFormat(
                                  'd MMM yyyy',
                                ).format(_project.endsOn!),
                              ),
                            if (_project.objective.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _Heading(context.tr('pjObjective')),
                              Text(_project.objective),
                            ],
                            if (_project.expectedResults.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _Heading(context.tr('pjExpected')),
                              Text(_project.expectedResults),
                            ],
                          ],
                        ),
                      ),
                      // Stepping back is always allowed once volunteered
                      // (the database's delete policy doesn't check project
                      // status either); only taking on a new project is
                      // limited to planned/active.
                      if ((_isVolunteer || canVolunteer) && !_canManage) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _toggleVolunteer,
                          icon: Icon(
                            _isVolunteer
                                ? Icons.check
                                : Icons.volunteer_activism,
                          ),
                          label: Text(
                            _isVolunteer
                                ? context.tr('pjStepBack')
                                : context.tr('pjVolunteer'),
                          ),
                        ),
                      ],
                      if (budget != null) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _Heading(context.tr('pjExpenses')),
                                  ),
                                  if (_canManage)
                                    TextButton(
                                      onPressed: _addExpense,
                                      child: Text(context.tr('pjAddExpense')),
                                    ),
                                ],
                              ),
                              _Line(
                                context.tr('pjBudget'),
                                formatMoney(budget.budget, _project.currency),
                              ),
                              _Line(
                                context.tr('pjSpent'),
                                formatMoney(budget.spent, _project.currency),
                              ),
                              _Line(
                                budget.overspent
                                    ? context.tr('pjOverspent')
                                    : context.tr('pjRemaining'),
                                formatMoney(
                                  budget.remaining.abs(),
                                  _project.currency,
                                ),
                                color: budget.overspent
                                    ? AppColors.error
                                    : null,
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: (budget.usedPercent / 100).clamp(0, 1),
                                  minHeight: 8,
                                  color: budget.overspent
                                      ? AppColors.error
                                      : AppColors.success,
                                  backgroundColor: AppColors.gray400.withValues(
                                    alpha: 0.2,
                                  ),
                                ),
                              ),
                              for (final e in _expenses)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(e.description),
                                  subtitle: Text(
                                    DateFormat('d MMM yyyy').format(e.spentOn),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        formatMoney(
                                          e.amount,
                                          _project.currency,
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (_canManage)
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                          ),
                                          onPressed: () async {
                                            await _service.deleteExpense(e.id);
                                            if (mounted) await _load();
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (_canSeeMoney || _tasks.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _Heading(context.tr('pjTasks')),
                                  ),
                                  if (_canManage)
                                    TextButton(
                                      onPressed: _addTask,
                                      child: Text(context.tr('pjAddTask')),
                                    ),
                                ],
                              ),
                              for (final t in _tasks)
                                CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: t.done,
                                  onChanged:
                                      (_canManage || t.assigneeId == _userId)
                                      ? (v) async {
                                          await _service.setTaskDone(
                                            t.id,
                                            v ?? false,
                                          );
                                          if (mounted) await _load();
                                        }
                                      : null,
                                  title: Text(
                                    t.title,
                                    style: TextStyle(
                                      decoration: t.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [
                                      if (t.assigneeId != null)
                                        _people[t.assigneeId] ?? '',
                                      if (t.dueOn != null)
                                        '${context.tr('pjDue')} ${DateFormat('d MMM').format(t.dueOn!)}',
                                    ].where((s) => s.isNotEmpty).join('  ·  '),
                                    style: TextStyle(
                                      color: t.isOverdue(DateTime.now())
                                          ? AppColors.error
                                          : AppColors.gray500,
                                    ),
                                  ),
                                  secondary: _canManage
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                          ),
                                          onPressed: () async {
                                            await _service.deleteTask(t.id);
                                            if (mounted) await _load();
                                          },
                                        )
                                      : null,
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (_canSeeMoney && _volunteers.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Heading(
                                '${context.tr('pjVolunteers')} (${_volunteers.length})',
                              ),
                              for (final v in _volunteers)
                                Text(
                                  (((v['users'] as Map?)?['full_name'] ?? '')
                                          as String)
                                      .ifEmpty(
                                        ((v['users'] as Map?)?['email'] ?? '')
                                            as String,
                                      ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (_canSeeMoney &&
                          (_project.finalReport ?? '').isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Heading(context.tr('pjReport')),
                              Text(_project.finalReport!),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: child,
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: AppColors.gray500)),
        ),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w600, color: color),
        ),
      ],
    ),
  );
}
