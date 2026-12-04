import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/project_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/project_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'projects_screen.dart' show projectStatusColor;

/// The parts of a project's page that the approval workflow and the money
/// records add: the steps, milestones, funds received, updates and history.
/// Every step is checked again by the database; this only decides what to show.
class ProjectExtras extends StatefulWidget {
  const ProjectExtras({
    super.key,
    required this.project,
    required this.expenses,
    required this.people,
    required this.userId,
    required this.canManage,
    required this.canApprove,
    required this.canSeeMoney,
    required this.canRecordMoney,
    required this.onChanged,
    this.platformAdmin = false,
    this.service,
  });

  final ProjectModel project;
  final List<ProjectExpense> expenses;
  final Map<String, String> people;
  final String userId;
  final bool canManage;
  final bool canApprove;
  final bool canSeeMoney;
  final bool canRecordMoney;
  final bool platformAdmin;

  /// Called after something changed, so the page reloads.
  final Future<void> Function() onChanged;
  final ProjectService? service;

  @override
  State<ProjectExtras> createState() => _ProjectExtrasState();
}

class _ProjectExtrasState extends State<ProjectExtras> {
  late final ProjectService _service = widget.service ?? ProjectService();
  List<ProjectMilestone> _milestones = [];
  List<ProjectFunding> _funding = [];
  List<ProjectUpdate> _updates = [];
  List<ProjectChange> _history = [];
  List<ProjectTask> _tasks = [];
  bool _loading = true;
  bool _busy = false;

  ProjectModel get _p => widget.project;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProjectExtras old) {
    super.didUpdateWidget(old);
    if (old.project.status != widget.project.status ||
        old.expenses.length != widget.expenses.length) {
      _load();
    }
  }

  Future<void> _load() async {
    final results = await Future.wait([
      _service.milestones(_p.id),
      widget.canSeeMoney
          ? _service.funding(_p.id)
          : Future.value(<ProjectFunding>[]),
      _service.updates(_p.id),
      widget.canManage || widget.canApprove
          ? _service.history(_p.id)
          : Future.value(<ProjectChange>[]),
      widget.canManage || widget.canApprove
          ? _service.tasks(_p.id)
          : Future.value(<ProjectTask>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _milestones = results[0] as List<ProjectMilestone>;
      _funding = results[1] as List<ProjectFunding>;
      _updates = results[2] as List<ProjectUpdate>;
      _history = results[3] as List<ProjectChange>;
      _tasks = results[4] as List<ProjectTask>;
      _loading = false;
    });
  }

  Future<void> _changed() async {
    await widget.onChanged();
    if (mounted) await _load();
  }

  void _toast(String m, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(m),
        backgroundColor: error ? Dash.absent : Dash.navy,
      ),
    );
  }

  Future<void> _step(Future<String?> Function() run, {String? done}) async {
    setState(() => _busy = true);
    final error = await run();
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      _toast(error, error: true);
    } else if (done != null) {
      _toast(context.tr(done));
    }
    await _changed();
  }

  /// Asks for a line of text (a reason, a report). The dialog owns its
  /// controller, so it is disposed only when the dialog is really gone.
  Future<String?> _ask(
    String titleKey, {
    String? hintKey,
    bool required = true,
    int lines = 3,
    String? helper,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _PromptDialog(
      title: context.tr(titleKey),
      label: context.tr(hintKey ?? 'pjReason'),
      confirm: context.tr('pjConfirm'),
      cancel: context.tr('cancel'),
      required: required,
      lines: lines,
      helper: helper,
    ),
  );

  // ------------------------------------------------------------ workflow

  Widget _workflow() {
    final actions = projectActionsFor(
      _p.status,
      manager: widget.canManage,
      approver: widget.canApprove,
      coordinator: _p.responsibleId == widget.userId,
      proposer: _p.createdBy == widget.userId,
      platformAdmin: widget.platformAdmin,
    );
    final color = projectStatusColor(_p.status);
    Widget btn(
      ProjectAction a,
      String key,
      IconData icon,
      VoidCallback run, {
      bool primary = false,
      Color? tint,
    }) {
      if (!actions.contains(a)) return const SizedBox.shrink();
      return primary
          ? FilledButton.icon(
              onPressed: _busy ? null : run,
              icon: Icon(icon, size: 18),
              label: Text(context.tr(key)),
              style: FilledButton.styleFrom(backgroundColor: tint ?? Dash.navy),
            )
          : OutlinedButton.icon(
              onPressed: _busy ? null : run,
              icon: Icon(icon, size: 18),
              label: Text(context.tr(key)),
              style: OutlinedButton.styleFrom(foregroundColor: tint),
            );
    }

    final blockers = closureBlockers(_tasks, _milestones);
    return _Box(
      title: context.tr('pjWorkflow'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  context.tr('pjStatus_${_p.status.value}'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr('pjStatusHelp_${_p.status.value}'),
                  style: const TextStyle(color: Dash.mute, fontSize: 12),
                ),
              ),
            ],
          ),
          if (_p.status == ProjectStatus.rejected &&
              (_p.decisionNote ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${context.tr('pjRejectedBecause')}: ${_p.decisionNote}',
                style: const TextStyle(color: Dash.absent),
              ),
            ),
          if (_p.status == ProjectStatus.cancelled &&
              (_p.cancelledReason ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${context.tr('pjCancelledBecause')}: ${_p.cancelledReason}',
                style: const TextStyle(color: Dash.absent),
              ),
            ),
          if (_p.createdBy == widget.userId &&
              widget.canApprove &&
              (_p.status == ProjectStatus.submitted ||
                  _p.status == ProjectStatus.underReview))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.tr('pjOwnProposal'),
                style: const TextStyle(color: Dash.mute, fontSize: 12),
              ),
            ),
          if (actions.contains(ProjectAction.complete) &&
              (blockers.tasks > 0 || blockers.milestones > 0))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context
                    .tr('pjOpenWork')
                    .replaceAll('{t}', '${blockers.tasks}')
                    .replaceAll('{m}', '${blockers.milestones}'),
                style: const TextStyle(color: Dash.late, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              btn(
                ProjectAction.submit,
                'pjSubmit',
                Icons.send,
                () => _step(() => _service.submit(_p.id), done: 'pjSubmitted'),
                primary: true,
              ),
              btn(
                ProjectAction.review,
                'pjTakeForReview',
                Icons.rate_review_outlined,
                () => _step(() => _service.review(_p.id)),
              ),
              btn(
                ProjectAction.approve,
                'pjApprove',
                Icons.check,
                () => _step(
                  () => _service.decide(_p.id, true),
                  done: 'pjApproved',
                ),
                primary: true,
                tint: Dash.present,
              ),
              btn(ProjectAction.reject, 'pjReject', Icons.close, () async {
                final why = await _ask('pjRejectTitle');
                if (why == null) return;
                await _step(
                  () => _service.decide(_p.id, false, note: why),
                  done: 'pjRejected',
                );
              }, tint: Dash.absent),
              btn(
                ProjectAction.start,
                'pjStart',
                Icons.play_arrow,
                () => _step(() => _service.start(_p.id), done: 'pjStarted'),
                primary: true,
              ),
              btn(
                ProjectAction.hold,
                'pjHold',
                Icons.pause,
                () => _step(() => _service.hold(_p.id, true)),
              ),
              btn(
                ProjectAction.resume,
                'pjResume',
                Icons.play_arrow,
                () => _step(() => _service.hold(_p.id, false)),
              ),
              btn(
                ProjectAction.complete,
                'pjComplete',
                Icons.flag,
                () async {
                  final report = await _ask(
                    'pjCompleteTitle',
                    hintKey: 'pjFinalReport',
                    lines: 6,
                    helper: context.tr('pjCompleteHelp'),
                  );
                  if (report == null) return;
                  await _step(
                    () => _service.close(_p.id, report),
                    done: 'pjCompleted2',
                  );
                },
                primary: true,
                tint: Dash.present,
              ),
              btn(ProjectAction.cancel, 'pjCancel', Icons.block, () async {
                final why = await _ask('pjCancelTitle');
                if (why == null) return;
                await _step(
                  () => _service.cancel(_p.id, why),
                  done: 'pjCancelled2',
                );
              }, tint: Dash.absent),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- milestones

  Future<void> _addMilestone() async {
    final title = TextEditingController();
    final desc = TextEditingController();
    DateTime? target;
    String? who;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: Text(d.tr('pjAddMilestone')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: d.tr('pjMilestoneName'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: desc,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: d.tr('evDescription'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    initialValue: who,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: d.tr('pjResponsible'),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(d.tr('pjNobody')),
                      ),
                      for (final e in widget.people.entries)
                        DropdownMenuItem<String?>(
                          value: e.key,
                          child: Text(e.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => who = v),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final dt = await showDatePicker(
                        context: d,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (dt != null) setState(() => target = dt);
                    },
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(
                      target == null
                          ? d.tr('pjTargetDate')
                          : DateFormat('d MMM y').format(target!),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(d.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(d.tr('evSave')),
            ),
          ],
        ),
      ),
    );
    // The controllers are left to the garbage collector: disposing them here
    // would break the dialog while it is still animating closed.
    final name = title.text;
    final text = desc.text;
    if (ok != true || name.trim().isEmpty) return;
    await _service.addMilestone(
      projectId: _p.id,
      title: name,
      description: text,
      targetOn: target,
      responsibleId: who,
    );
    await _changed();
  }

  Widget _milestonesBox() {
    final open = !_p.isClosed;
    return _Box(
      title: context.tr('pjMilestones'),
      action: widget.canManage && open
          ? TextButton(
              onPressed: _addMilestone,
              child: Text(context.tr('pjAddMilestone')),
            )
          : null,
      child: _milestones.isEmpty
          ? Text(
              context.tr('pjNoMilestones'),
              style: const TextStyle(color: Dash.mute),
            )
          : Column(
              children: [
                for (final m in _milestones)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: m.achieved,
                    onChanged: widget.canManage && open
                        ? (v) async {
                            await _service.setMilestoneAchieved(
                              m.id,
                              v ?? false,
                            );
                            await _changed();
                          }
                        : null,
                    title: Text(m.title),
                    subtitle: Text(
                      [
                        if (m.targetOn != null)
                          DateFormat('d MMM y').format(m.targetOn!),
                        if (m.responsibleId != null)
                          widget.people[m.responsibleId] ?? '',
                      ].where((s) => s.isNotEmpty).join('  ·  '),
                      style: TextStyle(
                        color: m.isLate(DateTime.now())
                            ? Dash.absent
                            : Dash.mute,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  // --------------------------------------------------------------- money

  Future<void> _addFunding() async {
    final amount = TextEditingController();
    final source = TextEditingController();
    final contributor = TextEditingController();
    final reference = TextEditingController();
    DateTime when = DateTime.now();
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: Text(d.tr('pjAddFunding')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amount,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: d.tr('pjAmount'),
                      prefixText: '${_p.currency} ',
                      errorText: error,
                      helperText: d.tr('pjCurrencyFixed'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: source,
                    decoration: InputDecoration(
                      labelText: d.tr('pjFundingSource'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: contributor,
                    decoration: InputDecoration(
                      labelText: d.tr('pjContributor'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reference,
                    decoration: InputDecoration(
                      labelText: d.tr('pjReference'),
                      helperText: d.tr('pjReferenceHelp'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final dt = await showDatePicker(
                        context: d,
                        initialDate: when,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (dt != null) setState(() => when = dt);
                    },
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(
                      '${d.tr('pjDateReceived')}: ${DateFormat('d MMM y').format(when)}',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(d.tr('cancel')),
            ),
            FilledButton(
              onPressed: () {
                final v = double.tryParse(
                  amount.text.replaceAll(',', '').trim(),
                );
                if (v == null || v <= 0) {
                  setState(() => error = d.tr('pjAmountInvalid'));
                  return;
                }
                Navigator.pop(d, true);
              },
              child: Text(d.tr('evSave')),
            ),
          ],
        ),
      ),
    );
    final value = double.tryParse(amount.text.replaceAll(',', '').trim());
    final src = source.text;
    final who = contributor.text;
    final ref = reference.text;
    if (ok != true || value == null) return;
    final err = await _service.addFunding(
      projectId: _p.id,
      amount: value,
      recordedBy: widget.userId,
      source: src,
      contributor: who,
      reference: ref,
      receivedOn: when,
    );
    if (!mounted) return;
    if (err != null) _toast(err, error: true);
    await _changed();
  }

  Widget _moneyBox() {
    final m = projectMoney(
      funding: _funding,
      expenses: widget.expenses,
      budget: _p.budget,
    );
    final target = _p.fundraisingTarget;
    final pct = fundraisingPercent(target, m.received);
    final cur = _p.currency;
    final canRecord =
        widget.canRecordMoney &&
        {
          ProjectStatus.approved,
          ProjectStatus.planned,
          ProjectStatus.active,
          ProjectStatus.onHold,
        }.contains(_p.status);
    final contributors = {
      for (final f in _funding)
        if (!f.isVoided && (f.contributor ?? '').trim().isNotEmpty)
          f.contributor!.trim().toLowerCase(),
    }.length;
    Widget line(String key, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(context.tr(key))),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
    final df = DateFormat('d MMM y');
    return _Box(
      title: context.tr('pjFinancials'),
      action: canRecord
          ? TextButton(
              onPressed: _addFunding,
              child: Text(context.tr('pjAddFunding')),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('pjOneCurrency').replaceAll('{c}', cur),
            style: const TextStyle(fontSize: 12, color: Dash.mute),
          ),
          const SizedBox(height: 6),
          if (_p.budget != null)
            line('pjApprovedBudget', formatMoney(_p.budget!, cur)),
          line('pjReceived', formatMoney(m.received, cur)),
          line('pjSpentLabel', formatMoney(m.spent, cur)),
          line(
            'pjRemainingFunds',
            formatMoney(m.remaining, cur),
            color: m.remaining < 0 ? Dash.absent : null,
          ),
          if (m.used != null)
            line(
              'pjUtilization',
              '${m.used!.toStringAsFixed(0)}%',
              color: m.used! > 100 ? Dash.absent : null,
            ),
          if (target != null) ...[
            const SizedBox(height: 8),
            Text(
              context.tr('pjFundraising'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            line('pjTarget', formatMoney(target, cur)),
            line('pjRaised', formatMoney(m.received, cur)),
            line(
              'pjStillNeeded',
              formatMoney((target - m.received).clamp(0, target), cur),
            ),
            if (contributors > 0) line('pjContributors', '$contributors'),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ((pct ?? 0) / 100).clamp(0, 1),
                minHeight: 8,
                color: Dash.gold,
                backgroundColor: Dash.line,
              ),
            ),
          ],
          if (_funding.isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              context.tr('pjFundsReceived'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final f in _funding)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  formatMoney(f.amount, f.currency),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    decoration: f.isVoided ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text(
                  [
                    df.format(f.receivedOn),
                    if (f.source.isNotEmpty) f.source,
                    if ((f.contributor ?? '').isNotEmpty) f.contributor!,
                    if ((f.reference ?? '').isNotEmpty) '#${f.reference}',
                    if (f.isVoided)
                      '${context.tr('pjVoided')}: ${f.voidReason ?? ''}',
                  ].join('  ·  '),
                ),
                trailing: widget.canRecordMoney && !f.isVoided
                    ? IconButton(
                        tooltip: context.tr('pjVoid'),
                        icon: const Icon(Icons.undo, size: 18),
                        onPressed: () async {
                          final why = await _ask('pjVoidTitle');
                          if (why == null) return;
                          final err = await _service.voidFunding(f.id, why);
                          if (!mounted) return;
                          if (err != null) _toast(err, error: true);
                          await _changed();
                        },
                      )
                    : null,
              ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------- updates

  Future<void> _postUpdate() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final progress = TextEditingController();
    final challenges = TextEditingController();
    final next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: Text(d.tr('pjPostUpdate')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (c, key, lines) in [
                    (title, 'pjUpdateTitle', 1),
                    (body, 'evDescription', 3),
                    (progress, 'pjProgressSummary', 2),
                    (challenges, 'pjChallenges', 2),
                    (next, 'pjNextSteps', 2),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                        controller: c,
                        maxLines: lines,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: d.tr(key),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(d.tr('cancel')),
            ),
            FilledButton(
              onPressed: title.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(d, true),
              child: Text(d.tr('pjPublish')),
            ),
          ],
        ),
      ),
    );
    final vals = [
      title.text,
      body.text,
      progress.text,
      challenges.text,
      next.text,
    ];
    if (ok != true) return;
    final err = await _service.postUpdate(
      projectId: _p.id,
      title: vals[0],
      body: vals[1],
      progressSummary: vals[2],
      challenges: vals[3],
      nextSteps: vals[4],
      createdBy: widget.userId,
    );
    if (!mounted) return;
    if (err != null) _toast(err, error: true);
    await _changed();
  }

  Widget _updatesBox() {
    final canPost =
        (widget.canManage || _p.responsibleId == widget.userId) &&
        !{
          ProjectStatus.draft,
          ProjectStatus.rejected,
          ProjectStatus.cancelled,
        }.contains(_p.status);
    if (_updates.isEmpty && !canPost) return const SizedBox.shrink();
    final f = DateFormat('d MMM y');
    return _Box(
      title: context.tr('pjUpdates'),
      action: canPost
          ? TextButton(
              onPressed: _postUpdate,
              child: Text(context.tr('pjPostUpdate')),
            )
          : null,
      child: _updates.isEmpty
          ? Text(
              context.tr('pjNoUpdates'),
              style: const TextStyle(color: Dash.mute),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final u in _updates)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.title,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${f.format(u.at)}${(u.by ?? '').isEmpty ? '' : ' · ${u.by}'}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Dash.mute,
                          ),
                        ),
                        if (u.body.isNotEmpty) Text(u.body),
                        for (final (key, text) in [
                          ('pjProgressSummary', u.progressSummary),
                          ('pjChallenges', u.challenges),
                          ('pjNextSteps', u.nextSteps),
                        ])
                          if ((text ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${context.tr(key)}: ',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    TextSpan(text: text),
                                  ],
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  // ------------------------------------------------------------- history

  String _show(String field, String? v) {
    if (v == null || v.isEmpty) return '—';
    if (field == 'status') return context.tr('pjStatus_$v');
    return v;
  }

  Widget _historyBox() {
    if (_history.isEmpty) return const SizedBox.shrink();
    final f = DateFormat('d MMM y, HH:mm');
    return _Box(
      title: context.tr('pjHistory'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in _history)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.oldValue == null && c.newValue != null
                        ? '${context.tr('pjField_${c.field}')}: ${_show(c.field, c.newValue)}'
                        : '${context.tr('pjField_${c.field}')}: ${_show(c.field, c.oldValue)} → ${_show(c.field, c.newValue)}',
                  ),
                  Text(
                    [
                      f.format(c.at),
                      if ((c.by ?? '').isNotEmpty) c.by!,
                      if ((c.note ?? '').isNotEmpty) c.note!,
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, color: Dash.mute),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      children: [
        if (widget.canManage ||
            widget.canApprove ||
            _p.createdBy == widget.userId)
          _workflow(),
        _milestonesBox(),
        if (widget.canSeeMoney) _moneyBox(),
        _updatesBox(),
        if (widget.canManage || widget.canApprove) _historyBox(),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Dash.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: Dash.navy,
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    ),
  );
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.label,
    required this.confirm,
    required this.cancel,
    required this.required,
    required this.lines,
    this.helper,
  });

  final String title;
  final String label;
  final String confirm;
  final String cancel;
  final bool required;
  final int lines;
  final String? helper;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.helper != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                widget.helper!,
                style: const TextStyle(color: Dash.mute),
              ),
            ),
          TextField(
            controller: _c,
            maxLines: widget.lines,
            maxLength: 500,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: widget.label,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.cancel),
      ),
      FilledButton(
        onPressed: !widget.required || _c.text.trim().isNotEmpty
            ? () => Navigator.pop(context, _c.text.trim())
            : null,
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(widget.confirm),
      ),
    ],
  );
}
