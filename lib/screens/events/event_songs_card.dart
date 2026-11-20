import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/repertoire_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/music_labels.dart';
import '../../widgets/ui_kit.dart';

/// The songs attached to an event, for everyone to see. People who organise
/// the event can add songs from Our List and remove them.
class EventSongsCard extends StatefulWidget {
  const EventSongsCard({
    super.key,
    required this.eventId,
    required this.choirId,
    required this.canManage,
  });

  final String eventId;
  final String choirId;
  final bool canManage;

  @override
  State<EventSongsCard> createState() => _EventSongsCardState();
}

class _EventSongsCardState extends State<EventSongsCard> {
  final _service = RepertoireService();
  List<EventSong> _songs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final songs = await _service.eventSongs(widget.eventId);
    if (!mounted) return;
    setState(() {
      _songs = songs;
      _loading = false;
    });
  }

  Future<void> _add() async {
    final all = await _service.songs(widget.choirId);
    if (!mounted) return;
    final taken = {for (final s in _songs) s.songId};
    final available = [
      for (final s in all)
        if (!s.archived && !taken.contains(s.id)) s,
    ];
    final picked = await showDialog<List<ChoirSong>>(
      context: context,
      builder: (_) => _PickSongsDialog(songs: available),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final ok = await _service.addEventSongs(
      widget.eventId,
      picked,
      startAt: _songs.length,
    );
    if (!mounted) return;
    if (!ok) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
  }

  Future<void> _remove(EventSong song) async {
    final ok = await _service.removeEventSong(song.id);
    if (!mounted) return;
    if (!ok) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    // Members see the card only when there is something to see.
    if (_loading || (_songs.isEmpty && !widget.canManage)) {
      return const SizedBox.shrink();
    }
    return SoftCard(
      margin: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.queue_music_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('evSongsTitle'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppColors.gray800,
                  ),
                ),
              ),
              if (widget.canManage)
                TextButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(context.tr('evAddSongs')),
                ),
            ],
          ),
          if (_songs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr('evNoSongsYet'),
                style: const TextStyle(color: AppColors.gray500),
              ),
            ),
          for (var i = 0; i < _songs.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _songs[i].title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if ([
                          _songs[i].composer,
                          _songs[i].musicalKey,
                          _songs[i].rhythm,
                        ].any((v) => v.isNotEmpty))
                          Text(
                            [
                              if (_songs[i].composer.isNotEmpty)
                                _songs[i].composer,
                              if (_songs[i].musicalKey.isNotEmpty)
                                _songs[i].musicalKey,
                              if (_songs[i].rhythm.isNotEmpty) _songs[i].rhythm,
                            ].join('  ·  '),
                            style: const TextStyle(
                              color: AppColors.gray500,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.canManage)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => _remove(_songs[i]),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Choose songs from Our List, with a search box.
class _PickSongsDialog extends StatefulWidget {
  const _PickSongsDialog({required this.songs});

  final List<ChoirSong> songs;

  @override
  State<_PickSongsDialog> createState() => _PickSongsDialogState();
}

class _PickSongsDialogState extends State<_PickSongsDialog> {
  final _picked = <String>{};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final s in widget.songs)
        if (q.isEmpty ||
            s.title.toLowerCase().contains(q) ||
            s.composer.toLowerCase().contains(q))
          s,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    return AlertDialog(
      title: Text(context.tr('evPickSongs')),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: context.tr('olSearch'),
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: widget.songs.isEmpty
                  ? Center(child: Text(context.tr('evNoMoreSongs')))
                  : ListView(
                      children: [
                        for (final s in shown)
                          CheckboxListTile(
                            dense: true,
                            value: _picked.contains(s.id),
                            onChanged: (v) => setState(
                              () => v == true
                                  ? _picked.add(s.id)
                                  : _picked.remove(s.id),
                            ),
                            title: Text(s.title),
                            subtitle: Text(
                              [
                                massPartLabel(context, s.category),
                                if (s.composer.isNotEmpty) s.composer,
                              ].join('  ·  '),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.pop(context, [
                  for (final s in widget.songs)
                    if (_picked.contains(s.id)) s,
                ]),
          child: Text('${context.tr('evAddSongs')} (${_picked.length})'),
        ),
      ],
    );
  }
}
