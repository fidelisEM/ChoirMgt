import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/choir_controller.dart';
import '../controllers/my_choir_permissions.dart';
import '../models/models.dart';
import '../screens/projects/projects_screen.dart';
import '../services/project_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../utils/choir_permissions.dart';
import '../utils/project_helpers.dart';
import 'custom_widgets.dart';

/// Dashboard summary for the committee and the board: how many projects are
/// running, finished or late, and how many tasks are overdue.
class ProjectsSummaryCard extends StatefulWidget {
  const ProjectsSummaryCard({super.key});

  @override
  State<ProjectsSummaryCard> createState() => _ProjectsSummaryCardState();
}

class _ProjectsSummaryCardState extends State<ProjectsSummaryCard> {
  ProjectsOverview? _overview;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final choirs = context.read<ChoirController>();
    final choirId =
        choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
    if (choirId == null) return;
    final perms = context.read<MyChoirPermissions>();
    final leader =
        perms.can(ChoirPermission.manageProjects, choirId) ||
        perms.can(ChoirPermission.overseeProjects, choirId);
    if (!leader) return;
    final service = ProjectService();
    final projects = await service.projects(choirId, leader: true);
    final tasks = await service.tasksForProjects(
      projects.map((p) => p.id).toList(),
    );
    if (!mounted) return;
    setState(
      () => _overview = ProjectsOverview.from(projects, tasks, DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = _overview;
    if (o == null || (o.active + o.completed + o.late) == 0) {
      return const SizedBox.shrink();
    }
    return GlassCard(
      onTap: () async {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const ProjectsScreen()));
        await _load();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('pjOverview'),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat('${o.active}', context.tr('pjActive'), AppColors.primary),
              _Stat(
                '${o.completed}',
                context.tr('pjCompleted'),
                AppColors.success,
              ),
              _Stat(
                '${o.late}',
                context.tr('pjLateProjects'),
                o.late > 0 ? AppColors.error : AppColors.gray500,
              ),
              _Stat(
                '${o.overdueTasks}',
                context.tr('pjOverdueTasks'),
                o.overdueTasks > 0 ? AppColors.error : AppColors.gray500,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.color);

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.gray500, fontSize: 12),
        ),
      ],
    ),
  );
}
