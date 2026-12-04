import '../../widgets/music_dialogs.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/repertoire_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/music_labels.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';
import 'song_form_screen.dart';

/// One song's record: code, section, rhythm, key, composer and language.
/// Managers can edit it or archive it. Pops true when something changed.
class SongDetailScreen extends StatefulWidget {
  const SongDetailScreen({
    super.key,
    required this.song,
    required this.canManage,
  });

  final ChoirSong song;
  final bool canManage;

  @override
  State<SongDetailScreen> createState() => _SongDetailScreenState();
}

class _SongDetailScreenState extends State<SongDetailScreen> {
  late final ChoirSong _song = widget.song;
  bool _changed = false;

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SongFormScreen(choirId: _song.choirId, song: _song),
      ),
    );
    // The form pops true after a save or a delete; leave so the list reloads.
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _toggleArchive() async {
    String? reason;
    if (!_song.archived) {
      reason = await askMusicReason(
        context,
        title: context.tr('muArchiveSongTitle'),
      );
      if (reason == null || !mounted) return;
    }
    final ok = await RepertoireService().setArchived(
      _song.id,
      !_song.archived,
      reason: reason,
    );
    if (!mounted) return;
    if (ok) {
      _changed = true;
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    String or(String v) => v.trim().isEmpty ? context.tr('olNotSpecified') : v;
    final rows = [
      (context.tr('olPart'), massPartLabel(context, _song.category)),
      (context.tr('olRhythm'), or(_song.rhythm)),
      (context.tr('olKey'), or(_song.musicalKey)),
      (context.tr('olComposer'), or(_song.composer)),
      (context.tr('olLanguage'), or(_song.language)),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('olSongDetails')),
          actions: [
            if (widget.canManage)
              IconButton(
                tooltip: context.tr('muHistory'),
                icon: const Icon(Icons.history),
                onPressed: () => showMusicHistory(context, refId: _song.id),
              ),
          ],
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: AppColors.backgroundGradient,
          ),
          child: PageColumn(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                HeroHeader(
                  icon: Icons.music_note_rounded,
                  title: _song.title,
                  subtitle: [
                    if (_song.code.isNotEmpty) _song.code,
                    massPartLabel(context, _song.category),
                  ].join('  ·  '),
                  stats: [
                    HeroStat(
                      _song.rhythm.isEmpty ? '—' : _song.rhythm,
                      context.tr('olRhythm'),
                    ),
                    HeroStat(
                      _song.musicalKey.isEmpty ? '—' : _song.musicalKey,
                      context.tr('olKey'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusPill(
                            _song.archived
                                ? context.tr('olArchived')
                                : context.tr('olActive'),
                            _song.archived
                                ? AppColors.gray500
                                : AppColors.success,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (final (label, value) in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 120,
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    color: AppColors.gray500,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  value,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 24),
                      Text(
                        context.tr('olRecordNote'),
                        style: const TextStyle(
                          color: AppColors.gray500,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.canManage)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _edit,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(context.tr('olEdit')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _toggleArchive,
                          icon: Icon(
                            _song.archived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _song.archived
                                ? context.tr('olUnarchive')
                                : context.tr('olArchive'),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
