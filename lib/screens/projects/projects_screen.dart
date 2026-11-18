import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/project_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/project_helpers.dart';
import '../../widgets/page_column.dart';
import 'project_detail_screen.dart';
import 'project_form_screen.dart';
import '../../widgets/ui_kit.dart';

Color projectStatusColor(ProjectStatus status) {
  switch (status) {
    case ProjectStatus.planned:
      return AppColors.gray500;
    case ProjectStatus.active:
      return AppColors.primary;
    case ProjectStatus.onHold:
      return AppColors.warning;
    case ProjectStatus.completed:
      return AppColors.success;
    case ProjectStatus.cancelled:
      return AppColors.error;
  }
}

/// The choir's projects. Leaders see every project with its budget; members
/// see the public ones and can volunteer.
class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final _service = ProjectService();
  List<ProjectModel> _projects = [];
  Map<String, List<ProjectTask>> _tasks = {};
  bool _loading = true;
  ProjectStatus? _filter;

  String? get _choirId {
    final choirs = context.read<ChoirController>();
    return choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
  }

  bool get _leader {
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.manageProjects, _choirId) ||
        perms.can(ChoirPermission.overseeProjects, _choirId);
  }

  bool get _canManage => context.read<MyChoirPermissions>().can(
    ChoirPermission.manageProjects,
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
    final projects = await _service.projects(choirId, leader: _leader);
    final tasks = _leader
        ? await _service.tasksForProjects(projects.map((p) => p.id).toList())
        : <ProjectTask>[];
    if (!mounted) return;
    setState(() {
      _projects = projects;
      _tasks = {
        for (final p in projects)
          p.id: tasks.where((t) => t.projectId == p.id).toList(),
      };
      _loading = false;
    });
  }

  Future<void> _create() async {
    final choirId = _choirId;
    if (choirId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProjectFormScreen(choirId: choirId)),
    );
    if (saved == true) await _load();
  }

  Future<void> _open(ProjectModel project) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjectDetailScreen(project: project),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _projects
        .where((p) => _filter == null || p.status == _filter)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('pjProjects')),
        actions: [
          if (_canManage)
            IconButton(
              tooltip: context.tr('pjNew'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _create,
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
                        title: context.tr('pjProjects'),
                        subtitle: context.tr('pjSubtitle'),
                        stats: [
                          HeroStat(
                            '${_projects.where((p) => p.status == ProjectStatus.active).length}',
                            context.tr('pjActive'),
                          ),
                          HeroStat(
                            '${_projects.where((p) => p.status == ProjectStatus.completed).length}',
                            context.tr('pjCompleted'),
                          ),
                          HeroStat(
                            '${_projects.where((p) => p.isLate(DateTime.now())).length}',
                            context.tr('pjLate'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(context.tr('reqFilter_all')),
                            selected: _filter == null,
                            onSelected: (_) => setState(() => _filter = null),
                          ),
                          for (final s in ProjectStatus.values)
                            ChoiceChip(
                              label: Text(context.tr('pjStatus_${s.value}')),
                              selected: _filter == s,
                              onSelected: (_) => setState(() => _filter = s),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (shown.isEmpty)
                        EmptyState(
                          icon: Icons.assignment_outlined,
                          text: context.tr('pjNone'),
                        ),
                      for (final p in shown)
                        _ProjectCard(
                          project: p,
                          tasks: _tasks[p.id] ?? const [],
                          onTap: () => _open(p),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.tasks,
    required this.onTap,
  });

  final ProjectModel project;
  final List<ProjectTask> tasks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = projectStatusColor(project.status);
    final progress = projectProgress(project, tasks);
    final late = project.isLate(DateTime.now());
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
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
                    project.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      color: AppColors.gray800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    context.tr('pjStatus_${project.status.value}'),
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                context.tr('pjArea_${project.area}'),
                if (project.startsOn != null)
                  DateFormat('d MMM yyyy').format(project.startsOn!),
                if (project.endsOn != null)
                  '→ ${DateFormat('d MMM yyyy').format(project.endsOn!)}',
              ].join('  ·  '),
              style: const TextStyle(color: AppColors.gray500, fontSize: 13),
            ),
            if (project.objective.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                project.objective,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress / 100,
                      minHeight: 8,
                      color: late ? AppColors.error : color,
                      backgroundColor: AppColors.gray400.withValues(alpha: 0.2),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$progress%',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (late) ...[
                  const SizedBox(width: 8),
                  Text(
                    context.tr('pjLate'),
                    style: const TextStyle(
                      color: AppColors.error,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
