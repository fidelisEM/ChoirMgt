import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/choir_logo.dart';
import '../../services/export_service.dart';
import '../../services/music_pdf.dart';
import '../../services/repertoire_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/helpers.dart';
import '../../utils/music_labels.dart';
import '../../utils/repertoire_tables.dart';
import '../../utils/spreadsheet_io.dart';
import '../../widgets/ui_kit.dart';
import 'song_detail_screen.dart';
import 'song_form_screen.dart';

/// The choir's own song list: add songs by hand or import a CSV or Excel
/// file, and export the list as Excel, CSV or PDF.
class OurListTab extends StatefulWidget {
  const OurListTab({
    super.key,
    required this.choirId,
    required this.choirName,
    this.logoUrl,
  });

  final String choirId;
  final String choirName;
  final String? logoUrl;

  @override
  State<OurListTab> createState() => _OurListTabState();
}

class _OurListTabState extends State<OurListTab> {
  final _service = RepertoireService();
  List<ChoirSong> _songs = [];
  String _query = '';
  String? _part;
  bool _loading = true;
  bool _selecting = false;
  bool _showArchived = false;
  String _sort = 'title';
  int _page = 0;
  int _pageSize = 25;
  final Set<String> _picked = {};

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
    final songs = await _service.songs(widget.choirId);
    if (!mounted) return;
    setState(() {
      _songs = songs;
      _loading = false;
    });
  }

  List<ChoirSong> get _shown {
    final q = _query.trim().toLowerCase();
    final list = [
      for (final s in _songs)
        if ((_showArchived || !s.archived) &&
            (_part == null || s.category == _part) &&
            (q.isEmpty ||
                s.title.toLowerCase().contains(q) ||
                s.composer.toLowerCase().contains(q)))
          s,
    ];
    String lower(String v) => v.toLowerCase();
    // Songs with nothing in the sorted field go last.
    int blankLast(String a, String b, int Function() compare) =>
        a.isEmpty != b.isEmpty ? (a.isEmpty ? 1 : -1) : compare();
    list.sort((a, b) {
      switch (_sort) {
        case 'code':
          return (a.songNo ?? 1 << 30).compareTo(b.songNo ?? 1 << 30);
        case 'section':
          final i =
              massParts.indexOf(a.category) - massParts.indexOf(b.category);
          return i != 0 ? i : lower(a.title).compareTo(lower(b.title));
        case 'composer':
          return blankLast(
            a.composer,
            b.composer,
            () => lower(a.composer).compareTo(lower(b.composer)),
          );
        case 'rhythm':
          return blankLast(
            a.rhythm,
            b.rhythm,
            () => a.rhythm.compareTo(b.rhythm) != 0
                ? a.rhythm.compareTo(b.rhythm)
                : lower(a.title).compareTo(lower(b.title)),
          );
        case 'key':
          return blankLast(a.musicalKey, b.musicalKey, () {
            final i = musicalKeys.indexOf(a.musicalKey);
            final j = musicalKeys.indexOf(b.musicalKey);
            return i != j
                ? (i < 0 ? 999 : i).compareTo(j < 0 ? 999 : j)
                : lower(a.title).compareTo(lower(b.title));
          });
        default:
          return lower(a.title).compareTo(lower(b.title));
      }
    });
    return list;
  }

  Future<void> _deletePicked() async {
    final count = _picked.length;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('olDeleteTitle')),
        content: Text(
          '$count ${context.tr('olDeleteBody')}\n\n${context.tr('olArchiveHint')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, 'archive'),
            child: Text(context.tr('olArchiveInstead')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, 'delete'),
            child: Text(context.tr('olDelete')),
          ),
        ],
      ),
    );
    if (choice == null) return;
    if (choice == 'archive') {
      final archived = await _service.archiveSongs(_picked.toList());
      if (!mounted) return;
      Helpers.showSuccessSnackbar('$archived ${context.tr('olArchivedCount')}');
      setState(() {
        _selecting = false;
        _picked.clear();
      });
      await _load();
      return;
    }
    final removed = await _service.deleteSongs(_picked.toList());
    if (!mounted) return;
    if (removed == count) {
      Helpers.showSuccessSnackbar('$removed ${context.tr('olDeleted')}');
    } else {
      Helpers.showErrorSnackbar('$removed / $count ${context.tr('olDeleted')}');
    }
    setState(() {
      _selecting = false;
      _picked.clear();
    });
    await _load();
  }

  Future<void> _open(ChoirSong song) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SongDetailScreen(song: song, canManage: _canManage),
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _edit([ChoirSong? song]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SongFormScreen(choirId: widget.choirId, song: song),
      ),
    );
    if (saved == true) await _load();
  }

  // -------------------------------------------------------------- import
  Future<void> _import() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;

    List<List<String>> rows;
    try {
      rows = file.name.toLowerCase().endsWith('.xlsx')
          ? decodeXlsx(bytes)
          : parseCsv(utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      Helpers.showErrorSnackbar(context.tr('olImportUnreadable'));
      return;
    }

    final result = parseSongRows(
      rows,
      choirId: widget.choirId,
      existing: _songs,
    );
    if (!mounted) return;
    if (result.songs.isEmpty) {
      Helpers.showErrorSnackbar(
        '${context.tr('olImportNothing')} '
        '(${result.duplicates} ${context.tr('olImportDuplicates')}, '
        '${result.withoutTitle} ${context.tr('olImportNoTitle')})',
      );
      return;
    }

    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('olImportTitle')),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${result.songs.length} ${context.tr('olImportNew')}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              if (result.duplicates > 0)
                Text(
                  '${result.duplicates} ${context.tr('olImportDuplicates')}',
                ),
              if (result.withoutTitle > 0)
                Text('${result.withoutTitle} ${context.tr('olImportNoTitle')}'),
              if (result.unknownParts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${context.tr('olImportUnknownParts')}: ${result.unknownParts.take(5).join(', ')}',
                    style: const TextStyle(color: AppColors.warning),
                  ),
                ),
              const Divider(height: 24),
              for (final s in result.songs.take(6))
                Text(
                  '• ${s.title}${s.composer.isEmpty ? '' : '  -  ${s.composer}'}',
                  overflow: TextOverflow.ellipsis,
                ),
              if (result.songs.length > 6)
                Text('… +${result.songs.length - 6}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('olImportAction')),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;

    final me = context.read<AuthController>().currentUser?.id ?? '';
    final saved = await _service.importSongs(result.songs, createdBy: me);
    if (!mounted) return;
    if (saved == result.songs.length) {
      Helpers.showSuccessSnackbar('$saved ${context.tr('olImported')}');
    } else {
      Helpers.showErrorSnackbar(
        '$saved / ${result.songs.length} ${context.tr('olImported')}',
      );
    }
    await _load();
  }

  // -------------------------------------------------------------- export
  List<String> get _headers => [
    context.tr('olTitle'),
    context.tr('olComposer'),
    context.tr('olPart'),
    context.tr('olLanguage'),
    context.tr('olKey'),
    context.tr('olRhythm'),
  ];

  Future<void> _export(String format, {bool template = false}) async {
    final rows = template
        ? songsTemplateRows(headers: _headers)
        : songsToRows(
            _songs,
            partLabel: (key) => massPartLabel(context, key),
            headers: _headers,
          );
    final name = template ? 'our-list-template' : 'our-list';
    final export = ExportService();
    String? saved;
    switch (format) {
      case 'xlsx':
        saved = await export.saveBytes(
          encodeXlsx(context.tr('olListSheet'), rows),
          '$name.xlsx',
        );
      case 'csv':
        saved = await export.saveBytes(
          Uint8List.fromList(utf8.encode(buildCsv(rows))),
          '$name.csv',
        );
      default:
        saved = await export.saveBytes(
          await buildSongListPdf(
            choirName: widget.choirName,
            title: context.tr('olListSheet'),
            rows: rows,
            logo: await fetchLogoBytes(widget.logoUrl),
          ),
          '$name.pdf',
        );
    }
    if (!mounted) return;
    if (saved == null) Helpers.showErrorSnackbar(context.tr('fileSaveFailed'));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final shown = _shown;
    final pages = shown.isEmpty ? 1 : (shown.length / _pageSize).ceil();
    final page = _page.clamp(0, pages - 1);
    final first = page * _pageSize;
    final onPage = shown.skip(first).take(_pageSize).toList();
    final usedParts = [
      for (final part in massParts)
        if (_songs.any((s) => s.category == part)) part,
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          HeroHeader(
            icon: Icons.queue_music_rounded,
            title: context.tr('olOurList'),
            subtitle: context.tr('olSubtitle'),
            stats: [
              HeroStat('${_songs.length}', context.tr('olSongs')),
              HeroStat('${usedParts.length}', context.tr('olParts')),
              HeroStat(
                '${{for (final s in _songs)
                  if (s.composer.isNotEmpty) s.composer.toLowerCase()}.length}',
                context.tr('olComposers'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (_canManage) ...[
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(context.tr('olAddSong')),
                ),
                if (_songs.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _selecting = true),
                    icon: const Icon(Icons.checklist, size: 18),
                    label: Text(context.tr('olSelect')),
                  ),
                OutlinedButton.icon(
                  onPressed: _import,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: Text(context.tr('olImport')),
                ),
              ],
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'template') {
                    _export('xlsx', template: true);
                  } else if (v == 'template-csv') {
                    _export('csv', template: true);
                  } else {
                    _export(v);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'xlsx',
                    child: Text(context.tr('olExportExcel')),
                  ),
                  PopupMenuItem(
                    value: 'csv',
                    child: Text(context.tr('olExportCsv')),
                  ),
                  PopupMenuItem(
                    value: 'pdf',
                    child: Text(context.tr('olExportPdf')),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'template',
                    child: Text(context.tr('olTemplateExcel')),
                  ),
                  PopupMenuItem(
                    value: 'template-csv',
                    child: Text(context.tr('olTemplateCsv')),
                  ),
                ],
                child: OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.download, size: 18),
                  label: Text(context.tr('olExport')),
                ),
              ),
            ],
          ),
          if (_selecting) ...[
            const SizedBox(height: 12),
            SoftCard(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${_picked.length} ${context.tr('olSelected')}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      final ids = shown.map((s) => s.id).toSet();
                      if (_picked.containsAll(ids)) {
                        _picked.removeAll(ids);
                      } else {
                        _picked.addAll(ids);
                      }
                    }),
                    child: Text(context.tr('olSelectAll')),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                    ),
                    onPressed: _picked.isEmpty ? null : _deletePicked,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(context.tr('olDelete')),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _selecting = false;
                      _picked.clear();
                    }),
                    child: Text(context.tr('cancel')),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() {
                    _query = v;
                    _page = 0;
                  }),
                  decoration: InputDecoration(
                    hintText: context.tr('olSearch'),
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: context.tr('olSortBy'),
                initialValue: _sort,
                onSelected: (v) => setState(() {
                  _sort = v;
                  _page = 0;
                }),
                itemBuilder: (context) => [
                  for (final (value, label) in [
                    ('title', context.tr('olTitle')),
                    ('code', context.tr('olCode')),
                    ('section', context.tr('olPart')),
                    ('composer', context.tr('olComposer')),
                    ('rhythm', context.tr('olRhythm')),
                    ('key', context.tr('olKey')),
                  ])
                    CheckedPopupMenuItem(
                      value: value,
                      checked: _sort == value,
                      child: Text(label),
                    ),
                ],
                child: OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.sort, size: 18),
                  label: Text(context.tr('olSortBy')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_songs.any((s) => s.archived))
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: Text(context.tr('olShowArchived')),
                selected: _showArchived,
                onSelected: (v) => setState(() {
                  _showArchived = v;
                  _page = 0;
                }),
              ),
            ),
          if (usedParts.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: Text(context.tr('reqFilter_all')),
                  selected: _part == null,
                  onSelected: (_) => setState(() {
                    _part = null;
                    _page = 0;
                  }),
                ),
                for (final part in usedParts)
                  ChoiceChip(
                    label: Text(massPartLabel(context, part)),
                    selected: _part == part,
                    onSelected: (_) => setState(() {
                      _part = part;
                      _page = 0;
                    }),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            EmptyState(
              icon: Icons.library_music_outlined,
              text: _songs.isEmpty
                  ? context.tr('olEmpty')
                  : context.tr('olNoMatch'),
            ),
          for (final s in onPage)
            SoftCard(
              onTap: _selecting && _canManage
                  ? () => setState(
                      () => _picked.contains(s.id)
                          ? _picked.remove(s.id)
                          : _picked.add(s.id),
                    )
                  : () => _open(s),
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  if (_selecting)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Icon(
                        _picked.contains(s.id)
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        color: _picked.contains(s.id)
                            ? AppColors.primary
                            : AppColors.gray400,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.gray800,
                          ),
                        ),
                        if (s.composer.isNotEmpty ||
                            s.language.isNotEmpty ||
                            s.musicalKey.isNotEmpty ||
                            s.rhythm.isNotEmpty ||
                            s.code.isNotEmpty)
                          Text(
                            [
                              if (s.code.isNotEmpty) s.code,
                              if (s.composer.isNotEmpty) s.composer,
                              if (s.rhythm.isNotEmpty) s.rhythm,
                              if (s.language.isNotEmpty) s.language,
                              if (s.musicalKey.isNotEmpty)
                                '${context.tr('olKey')} ${s.musicalKey}',
                            ].join('  ·  '),
                            style: const TextStyle(
                              color: AppColors.gray500,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(
                    massPartLabel(context, s.category),
                    AppColors.primary,
                  ),
                ],
              ),
            ),
          if (shown.length > 10)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    '${first + 1}–${first + onPage.length} ${context.tr('olOf')} ${shown.length} ${context.tr('olSongs').toLowerCase()}',
                    style: const TextStyle(color: AppColors.gray500),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButton<int>(
                        value: _pageSize,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final n in const [10, 25, 50, 100])
                            DropdownMenuItem(
                              value: n,
                              child: Text('$n ${context.tr('olPerPage')}'),
                            ),
                        ],
                        onChanged: (n) => setState(() {
                          _pageSize = n ?? _pageSize;
                          _page = 0;
                        }),
                      ),
                      IconButton(
                        tooltip: context.tr('olPrevious'),
                        icon: const Icon(Icons.chevron_left),
                        onPressed: page == 0
                            ? null
                            : () => setState(() => _page = page - 1),
                      ),
                      Text('${page + 1} / $pages'),
                      IconButton(
                        tooltip: context.tr('olNext'),
                        icon: const Icon(Icons.chevron_right),
                        onPressed: page >= pages - 1
                            ? null
                            : () => setState(() => _page = page + 1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
