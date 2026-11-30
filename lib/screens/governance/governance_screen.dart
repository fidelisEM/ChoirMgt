import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../services/member_service.dart';
import '../../services/project_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/governance_helpers.dart';
import '../../utils/helpers.dart';
import '../../utils/member_summaries.dart';
import '../../utils/project_helpers.dart';
import '../../widgets/page_column.dart';
import 'meeting_form_screen.dart';
import '../../widgets/ui_kit.dart';
import 'objective_form_screen.dart';
import 'resolution_form_screen.dart';
import 'risk_form_screen.dart';

/// The board's workspace: an overview, meetings with minutes, resolutions
/// with votes, annual objectives and the risk register.
class GovernanceScreen extends StatefulWidget {
  const GovernanceScreen({super.key});

  @override
  State<GovernanceScreen> createState() => _GovernanceScreenState();
}

class _GovernanceScreenState extends State<GovernanceScreen> {
  final _service = GovernanceService();
  List<BoardMeeting> _meetings = [];
  List<BoardResolution> _resolutions = [];
  List<BoardObjective> _objectives = [];
  List<BoardRisk> _risks = [];
  Map<String, List<ResolutionVote>> _votes = {};
  Map<String, String> _people = {};
  ProjectsOverview? _projects;
  double _collected = 0;
  int _members = 0;
  bool _loading = true;

  String? get _choirId {
    final choirs = context.read<ChoirController>();
    return choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
  }

  String get _me => context.read<AuthController>().currentUser?.id ?? '';

  bool get _canVote => context.read<MyChoirPermissions>().can(
    ChoirPermission.voteResolutions,
    _choirId,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final choirId = _choirId;
    if (choirId == null) {
      setState(() => _loading = false);
      return;
    }
    final year = DateTime.now().year;
    final projectService = ProjectService();
    final results = await Future.wait([
      _service.meetings(choirId),
      _service.resolutions(choirId),
      _service.objectives(choirId),
      _service.risks(choirId),
      _service.collectedThisYear(choirId, year),
      _service.activeMemberCount(choirId),
      projectService.projects(choirId, leader: true),
      MemberService().getChoirMembersWithUserInfo(choirId),
    ]);
    final resolutions = results[1] as List<BoardResolution>;
    final votes = <String, List<ResolutionVote>>{};
    for (final r in resolutions.where(
      (r) => r.status == ResolutionStatus.proposed,
    )) {
      votes[r.id] = await _service.votes(r.id);
    }
    final projects = results[6] as List<ProjectModel>;
    final tasks = await projectService.tasksForProjects(
      projects.map((p) => p.id).toList(),
    );
    final members = results[7] as List<Map<String, dynamic>>;
    if (!mounted) return;
    setState(() {
      _meetings = results[0] as List<BoardMeeting>;
      _resolutions = resolutions;
      _objectives = results[2] as List<BoardObjective>;
      _risks = results[3] as List<BoardRisk>;
      _collected = results[4] as double;
      _members = results[5] as int;
      _votes = votes;
      _projects = ProjectsOverview.from(projects, tasks, DateTime.now());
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

  // ------------------------------------------------------------ meetings
  Future<void> _openMeeting([BoardMeeting? meeting]) async {
    final choirId = _choirId;
    if (choirId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MeetingFormScreen(choirId: choirId, meeting: meeting),
      ),
    );
    if (saved == true) await _load();
  }

  // --------------------------------------------------------- resolutions
  Future<void> _editResolution([BoardResolution? existing]) async {
    final choirId = _choirId;
    if (choirId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ResolutionFormScreen(
          choirId: choirId,
          people: _people,
          meetings: _meetings,
          resolution: existing,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _vote(BoardResolution r, String vote) async {
    final ok = await _service.vote(r.id, _me, vote);
    if (!ok && mounted) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
  }

  // ---------------------------------------------------------- objectives
  Future<void> _editObjective([BoardObjective? existing]) async {
    final choirId = _choirId;
    if (choirId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ObjectiveFormScreen(
          choirId: choirId,
          people: _people,
          objective: existing,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  // --------------------------------------------------------------- risks
  Future<void> _editRisk([BoardRisk? existing]) async {
    final choirId = _choirId;
    if (choirId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            RiskFormScreen(choirId: choirId, people: _people, risk: existing),
      ),
    );
    if (saved == true) await _load();
  }

  // --------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('gvGovernance')),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: context.tr('gvOverview')),
              Tab(text: context.tr('gvMeetings')),
              Tab(text: context.tr('gvResolutions')),
              Tab(text: context.tr('gvObjectives')),
              Tab(text: context.tr('gvRisks')),
            ],
          ),
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: AppColors.backgroundGradient,
          ),
          child: PageColumn(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    children: [
                      _overview(context),
                      _meetingsTab(context),
                      _resolutionsTab(context),
                      _objectivesTab(context),
                      _risksTab(context),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _list(List<Widget> children, VoidCallback onAdd, String addLabel) =>
      RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add, size: 18),
                label: Text(addLabel),
              ),
            ),
            const SizedBox(height: 12),
            if (children.isEmpty)
              EmptyState(
                icon: Icons.inbox_outlined,
                text: context.tr('pjNone'),
              ),
            ...children,
          ],
        ),
      );

  Widget _overview(BuildContext context) {
    final overview = BoardOverview.from(
      objectives: _objectives,
      resolutions: _resolutions,
      risks: _risks,
      meetings: _meetings,
      now: DateTime.now(),
      year: DateTime.now().year,
    );
    final projects = _projects;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          HeroHeader(
            icon: Icons.gavel_rounded,
            title: context.tr('gvGovernance'),
            subtitle: DateFormat('EEEE d MMMM').format(DateTime.now()),
            stats: [
              HeroStat(
                '${overview.objectivesProgress}%',
                context.tr('gvAnnualObjectives'),
              ),
              HeroStat(
                '${overview.pendingResolutions}',
                context.tr('gvPending'),
              ),
              HeroStat('${overview.highRisks}', context.tr('gvHighRisks')),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Kpi(
                '${overview.objectives}',
                context.tr('gvAnnualObjectives'),
                '${overview.objectivesProgress}% ${context.tr('pjProgress')}',
                AppColors.primary,
              ),
              _Kpi(
                '${projects?.active ?? 0}',
                context.tr('pjActive'),
                '${projects?.late ?? 0} ${context.tr('pjLateProjects')}',
                (projects?.late ?? 0) > 0 ? AppColors.error : AppColors.success,
              ),
              _Kpi(
                '${overview.pendingResolutions}',
                context.tr('gvPending'),
                '${overview.overdueResolutions} ${context.tr('gvOverdue')}',
                overview.overdueResolutions > 0
                    ? AppColors.error
                    : AppColors.warning,
              ),
              _Kpi(
                '${overview.highRisks}',
                context.tr('gvHighRisks'),
                context.tr('gvRisks'),
                overview.highRisks > 0 ? AppColors.error : AppColors.success,
              ),
              _Kpi(
                formatMoney(_collected, 'TZS'),
                context.tr('gvCollected'),
                '${DateTime.now().year}',
                AppColors.success,
              ),
              _Kpi(
                '$_members',
                context.tr('gvActiveMembers'),
                context.tr('gvMembersNote'),
                AppColors.primary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Panel(
            title: context.tr('gvNextMeeting'),
            child: overview.nextMeeting == null
                ? Text(
                    context.tr('pjNone'),
                    style: const TextStyle(color: AppColors.gray500),
                  )
                : Text(
                    '${overview.nextMeeting!.title}\n${DateFormat('EEE d MMM yyyy, HH:mm').format(overview.nextMeeting!.heldAt)}',
                  ),
          ),
        ],
      ),
    );
  }

  Widget _meetingsTab(BuildContext context) => _list(
    [
      for (final m in _meetings)
        _Panel(
          onTap: () => _openMeeting(m),
          title: m.title,
          trailing: m.approved
              ? _Chip(context.tr('gvApproved'), AppColors.success)
              : _Chip(context.tr('evDraft'), AppColors.gray500),
          child: Text(
            '${context.tr('gvKind_${m.kind}')}  ·  ${DateFormat('d MMM yyyy, HH:mm').format(m.heldAt)}'
            '${m.venue.isEmpty ? '' : '  ·  ${m.venue}'}',
            style: const TextStyle(color: AppColors.gray500),
          ),
        ),
    ],
    () => _openMeeting(),
    context.tr('gvNewMeeting'),
  );

  Widget _resolutionsTab(BuildContext context) {
    final now = DateTime.now();
    return _list(
      [
        for (final r in _resolutions)
          _Panel(
            onTap: () => _editResolution(r),
            title: r.title,
            trailing: _Chip(
              context.tr('gvRes_${r.status.name}'),
              switch (r.status) {
                ResolutionStatus.approved => AppColors.success,
                ResolutionStatus.implemented => AppColors.primary,
                ResolutionStatus.rejected => AppColors.error,
                ResolutionStatus.deferred => AppColors.warning,
                ResolutionStatus.proposed => AppColors.gray500,
              },
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r.description.isNotEmpty) Text(r.description),
                const SizedBox(height: 4),
                Text(
                  [
                    if (r.responsibleId != null) _people[r.responsibleId] ?? '',
                    if (r.deadline != null)
                      '${context.tr('gvDeadline')} ${DateFormat('d MMM yyyy').format(r.deadline!)}',
                  ].where((s) => s.isNotEmpty).join('  ·  '),
                  style: TextStyle(
                    color: r.isOverdue(now)
                        ? AppColors.error
                        : AppColors.gray500,
                    fontSize: 13,
                  ),
                ),
                if (r.status == ResolutionStatus.proposed) _voting(context, r),
              ],
            ),
          ),
      ],
      () => _editResolution(),
      context.tr('gvNewResolution'),
    );
  }

  Widget _voting(BuildContext context, BoardResolution r) {
    final votes = _votes[r.id] ?? const <ResolutionVote>[];
    final tally = VoteTally.from(votes);
    final mine = votes.where((v) => v.userId == _me).firstOrNull?.vote;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${context.tr('gvVoteApprove')}: ${tally.approve}   ·   ${context.tr('gvVoteReject')}: ${tally.reject}   ·   ${context.tr('gvVoteAbstain')}: ${tally.abstain}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          if (_canVote)
            Wrap(
              spacing: 8,
              children: [
                for (final v in const ['approve', 'reject', 'abstain'])
                  ChoiceChip(
                    label: Text(context.tr('gvVote_$v')),
                    selected: mine == v,
                    onSelected: (_) => _vote(r, v),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _objectivesTab(BuildContext context) => _list(
    [
      for (final o in _objectives)
        _Panel(
          onTap: () => _editObjective(o),
          title: '${o.year}  ·  ${o.title}',
          trailing: _Chip(
            context.tr('gvObj_${o.status}'),
            o.status == 'achieved'
                ? AppColors.success
                : (o.status == 'dropped'
                      ? AppColors.gray500
                      : AppColors.primary),
          ),
          child: Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: o.progress / 100,
                    minHeight: 8,
                    backgroundColor: AppColors.gray400.withValues(alpha: 0.2),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${o.progress}%',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
    ],
    () => _editObjective(),
    context.tr('gvNewObjective'),
  );

  Widget _risksTab(BuildContext context) {
    final sorted = [..._risks]
      ..sort((a, b) {
        if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
        return b.score.compareTo(a.score);
      });
    return _list(
      [
        for (final r in sorted)
          _Panel(
            onTap: () => _editRisk(r),
            title: r.title,
            trailing: _Chip(
              context.tr('gvLevelName_${r.level}'),
              switch (r.level) {
                'high' => AppColors.error,
                'medium' => AppColors.warning,
                _ => AppColors.success,
              },
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${context.tr('gvRisk_${r.status}')}  ·  ${context.tr('gvLikelihood')} ${context.tr('gvLevel_${r.likelihood}')}  ·  ${context.tr('gvImpact')} ${context.tr('gvLevel_${r.impact}')}',
                  style: const TextStyle(
                    color: AppColors.gray500,
                    fontSize: 13,
                  ),
                ),
                if (r.mitigation.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(r.mitigation),
                ],
              ],
            ),
          ),
      ],
      () => _editRisk(),
      context.tr('gvNewRisk'),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.value, this.label, this.note, this.color);

  final String value;
  final String label;
  final String note;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 200,
    padding: const EdgeInsets.all(14),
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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(
          note,
          style: const TextStyle(color: AppColors.gray500, fontSize: 12),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.child,
    this.trailing,
    this.onTap,
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: AppColors.gray800,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}
