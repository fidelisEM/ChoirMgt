import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/repertoire_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../widgets/ui_kit.dart';
import 'programme_screen.dart';

/// The choir's service programmes, newest first, with a button to make a new
/// one. Opening one shows the order of the service and lets it be exported.
class ProgrammeTab extends StatefulWidget {
  const ProgrammeTab({
    super.key,
    required this.choirId,
    required this.choirName,
    this.logoUrl,
  });

  final String choirId;
  final String choirName;
  final String? logoUrl;

  @override
  State<ProgrammeTab> createState() => _ProgrammeTabState();
}

class _ProgrammeTabState extends State<ProgrammeTab> {
  List<ServiceProgramme> _programmes = [];
  bool _loading = true;

  bool get _canManage {
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.manageEvents, widget.choirId) ||
        perms.can(ChoirPermission.manageRehearsals, widget.choirId);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await RepertoireService().programmes(widget.choirId);
    if (!mounted) return;
    setState(() {
      _programmes = rows;
      _loading = false;
    });
  }

  Future<void> _open([
    ServiceProgramme? programme,
    ServiceProgramme? copyFrom,
  ]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProgrammeScreen(
          choirId: widget.choirId,
          choirName: widget.choirName,
          logoUrl: widget.logoUrl,
          programme: programme,
          copyFrom: copyFrom,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final today = DateTime.now();
    final upcoming =
        _programmes
            .where(
              (p) => !p.serviceDate.isBefore(
                DateTime(today.year, today.month, today.day),
              ),
            )
            .toList()
          ..sort((a, b) => a.serviceDate.compareTo(b.serviceDate));
    final past = _programmes
        .where(
          (p) => p.serviceDate.isBefore(
            DateTime(today.year, today.month, today.day),
          ),
        )
        .toList();

    Widget tile(ServiceProgramme p) => SoftCard(
      onTap: () => _open(p),
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  DateFormat('d').format(p.serviceDate),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  DateFormat('MMM').format(p.serviceDate).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                Text(
                  [
                    DateFormat('EEEE').format(p.serviceDate),
                    if (p.timeText.isNotEmpty) p.timeText,
                    if (p.venue.isNotEmpty) p.venue,
                  ].join('  ·  '),
                  style: const TextStyle(
                    color: AppColors.gray500,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (_canManage)
            IconButton(
              tooltip: context.tr('pgCopy'),
              icon: const Icon(Icons.copy_outlined, size: 20),
              color: AppColors.gray500,
              onPressed: () => _open(null, p),
            ),
          const Icon(Icons.chevron_right, color: AppColors.gray400),
        ],
      ),
    );

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          HeroHeader(
            icon: Icons.church_rounded,
            title: context.tr('pgServiceProgramme'),
            subtitle: context.tr('pgSubtitle'),
            stats: [
              HeroStat('${upcoming.length}', context.tr('pgUpcoming')),
              HeroStat('${_programmes.length}', context.tr('pgAll')),
            ],
          ),
          const SizedBox(height: 14),
          if (_canManage)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => _open(),
                icon: const Icon(Icons.add, size: 18),
                label: Text(context.tr('pgNewProgramme')),
              ),
            ),
          const SizedBox(height: 12),
          if (_programmes.isEmpty)
            EmptyState(
              icon: Icons.event_note_outlined,
              text: context.tr('pgEmpty'),
            ),
          if (upcoming.isNotEmpty) ...[
            SectionTitle(context.tr('pgUpcoming')),
            for (final p in upcoming) tile(p),
          ],
          if (past.isNotEmpty) ...[
            SectionTitle(context.tr('pgPast')),
            for (final p in past) tile(p),
          ],
        ],
      ),
    );
  }
}
