import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/language_controller.dart';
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
import '../../services/governance_directory_service.dart';
import 'gov_appointments_tab.dart';
import 'gov_committees_tab.dart';
import 'gov_common.dart';
import 'gov_documents_tab.dart';
import 'gov_elections_tab.dart';
import 'gov_history_tab.dart';
import 'gov_meetings_tab.dart';
import 'gov_overview_cards.dart';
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

class _GovernanceScreenState extends State<GovernanceScreen>
    with SingleTickerProviderStateMixin {
  final _service = GovernanceService();
  final _dirService = GovernanceDirectoryService();
  GovCtx? _ctx;
  int _overviewTick = 0;
  String? _loadedChoir;
  late final TabController _tabs = TabController(length: 11, vsync: this);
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
    for (final r in resolutions.where((r) => r.status.isPending)) {
      votes[r.id] = await _service.votes(r.id);
    }
    final projects = results[6] as List<ProjectModel>;
    final tasks = await projectService.tasksForProjects(
      projects.map((p) => p.id).toList(),
    );
    final members = results[7] as List<Map<String, dynamic>>;
    final positions = await _dirService.positions(choirId);
    final committees = await _dirService.committees(choirId);
    if (!mounted) return;
    final auth = context.read<AuthController>().currentUser;
    final choirs = context.read<ChoirController>();
    final perms = context.read<MyChoirPermissions>();
    _loadedChoir = choirId;
    _overviewTick++;
    _ctx = GovCtx(
      choirId: choirId,
      choirName: choirs.selectedChoir?.name ?? '',
      me: auth?.id ?? '',
      userName: auth?.fullName ?? '',
      service: _dirService,
      members: [
        for (final m in members)
          GovMember(
            id: '${m['id']}',
            name: (((m['users'] as Map?)?['full_name'] ?? '') as String).isEmpty
                ? (((m['users'] as Map?)?['email'] ?? '') as String)
                : ((m['users'] as Map)['full_name'] as String),
            number: '${m['member_id'] ?? m['registration_number'] ?? ''}',
            userId: m['user_id'] as String?,
            active: '${m['status']}' == 'active',
          ),
      ],
      positions: positions,
      committees: committees,
      canConfigure: perms.can(ChoirPermission.assignRoles, choirId),
      swahili: context.read<LanguageController>().locale.languageCode == 'sw',
      reload: _load,
    );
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
    // Another choir was chosen: read everything again for it.
    final selected = context.watch<ChoirController>().selectedChoir?.id;
    if (!_loading &&
        selected != null &&
        _loadedChoir != null &&
        selected != _loadedChoir) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && selected != _loadedChoir) {
          setState(() => _loading = true);
          _load();
        }
      });
    }
    final ctx = _ctx;
    const tabNames = [
      'gvOverview',
      'gvBoardMembers',
      'gvLeadership',
      'gvCommittees',
      'gvMeetings',
      'gvDecisions',
      'gvDocuments',
      'gvElections',
      'gvHistory',
      'gvObjectives',
      'gvRisks',
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('gvGovernance')),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: [for (final k in tabNames) Tab(text: context.tr(k))],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          maxWidth: 1100,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ctx == null
              ? Center(child: Text(context.tr('pjNone')))
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _overview(context),
                    GovAppointmentsTab(
                      key: ValueKey('board-${ctx.choirId}'),
                      ctx: ctx,
                      body: 'board',
                    ),
                    GovAppointmentsTab(
                      key: ValueKey('office-${ctx.choirId}'),
                      ctx: ctx,
                      body: 'office',
                    ),
                    GovCommitteesTab(
                      key: ValueKey('cm-${ctx.choirId}'),
                      ctx: ctx,
                    ),
                    GovMeetingsTab(
                      key: ValueKey('mt-${ctx.choirId}'),
                      ctx: ctx,
                    ),
                    _resolutionsTab(context),
                    GovDocumentsTab(
                      key: ValueKey('doc-${ctx.choirId}'),
                      ctx: ctx,
                    ),
                    GovElectionsTab(
                      key: ValueKey('el-${ctx.choirId}'),
                      ctx: ctx,
                    ),
                    GovHistoryTab(key: ValueKey('hi-${ctx.choirId}'), ctx: ctx),
                    _objectivesTab(context),
                    _risksTab(context),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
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
          if (_ctx != null)
            GovOverviewCards(
              key: ValueKey('ov-${_ctx!.choirId}-$_overviewTick'),
              ctx: _ctx!,
              onOpen: (tab) => _tabs.animateTo(
                const {
                      'board': 1,
                      'leadership': 2,
                      'committees': 3,
                      'meetings': 4,
                      'decisions': 5,
                      'history': 8,
                    }[tab] ??
                    0,
              ),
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

  Widget _resolutionsTab(BuildContext context) {
    final now = DateTime.now();
    return _list(
      [
        for (final r in _resolutions)
          _Panel(
            onTap: () => _editResolution(r),
            title: r.title,
            trailing: _Chip(
              context.tr('gvRes_${r.status.value}'),
              switch (r.status) {
                ResolutionStatus.approved => AppColors.success,
                ResolutionStatus.implemented ||
                ResolutionStatus.completed => AppColors.primary,
                ResolutionStatus.inProgress => AppColors.primary,
                ResolutionStatus.rejected => AppColors.error,
                ResolutionStatus.deferred => AppColors.warning,
                ResolutionStatus.proposed ||
                ResolutionStatus.underReview => AppColors.gray500,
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
                if (r.status.isPending) _voting(context, r),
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
