import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/community_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/community_helpers.dart';
import '../../utils/voice_part.dart';
import '../../widgets/ui_kit.dart';

/// The members who agreed to be listed: a photo, a name and a voice part.
/// There are no contact details or records here.
class DirectoryTab extends StatefulWidget {
  const DirectoryTab({super.key, required this.choirId});

  final String choirId;

  @override
  State<DirectoryTab> createState() => _DirectoryTabState();
}

class _DirectoryTabState extends State<DirectoryTab> {
  List<DirectoryEntry> _entries = [];
  String _query = '';
  String? _voice;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await CommunityService().directory(widget.choirId);
    if (!mounted) return;
    setState(() {
      _entries = rows;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final shown = filterDirectory(_entries, query: _query, voicePart: _voice);
    final counts = voicePartCounts(_entries);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          HeroHeader(
            icon: Icons.groups_rounded,
            title: context.tr('cmDirectory'),
            subtitle: context.tr('cmShowInDirectoryNote'),
            stats: [
              HeroStat('${_entries.length}', context.tr('members')),
              HeroStat('${counts.length}', context.tr('reqVoicePart')),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: context.tr('cmSearchMembers'),
              prefixIcon: const Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(context.tr('reqFilter_all')),
                selected: _voice == null,
                onSelected: (_) => setState(() => _voice = null),
              ),
              for (final part in voiceParts)
                ChoiceChip(
                  label: Text(
                    '${voicePartLabel(context, part)} (${counts[part] ?? 0})',
                  ),
                  selected: _voice == part,
                  onSelected: (_) => setState(() => _voice = part),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            EmptyState(
              icon: Icons.person_search_outlined,
              text: context.tr('cmNoMembers'),
            ),
          for (final e in shown)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    backgroundImage: (e.photoUrl ?? '').isEmpty
                        ? null
                        : NetworkImage(e.photoUrl!),
                    child: (e.photoUrl ?? '').isEmpty
                        ? Text(
                            e.fullName.isEmpty
                                ? '?'
                                : e.fullName[0].toUpperCase(),
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      e.fullName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.gray800,
                      ),
                    ),
                  ),
                  if (e.voicePart != null)
                    Text(
                      voicePartLabel(context, e.voicePart!),
                      style: const TextStyle(color: AppColors.gray500),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
