import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
import '../../utils/programme_message.dart';
import '../../utils/repertoire_tables.dart';
import '../../utils/spreadsheet_io.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// One service programme: when and where, and the order of the service with
/// the song and who leads each part. People who run music arrange it by
/// dragging; everyone else reads it. It exports as PDF, Excel or CSV.
class ProgrammeScreen extends StatefulWidget {
  const ProgrammeScreen({
    super.key,
    required this.choirId,
    required this.choirName,
    this.logoUrl,
    this.programme,
    this.copyFrom,
  });

  final String choirId;
  final String choirName;
  final String? logoUrl;
  final ServiceProgramme? programme;

  /// Start a new programme from this one: same service, parts and songs, a
  /// week later. Nothing is saved until the user saves.
  final ServiceProgramme? copyFrom;

  @override
  State<ProgrammeScreen> createState() => _ProgrammeScreenState();
}

class _ProgrammeScreenState extends State<ProgrammeScreen> {
  final _service = RepertoireService();
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: _source?.title ?? '');
  late final _venue = TextEditingController(text: _source?.venue ?? '');
  late final _notes = TextEditingController(text: _source?.notes ?? '');
  late DateTime _date = widget.programme?.serviceDate ?? _copiedDate();
  late TimeOfDay? _time = _source?.serviceTime == null
      ? const TimeOfDay(hour: 9, minute: 0)
      : TimeOfDay(
          hour: _source!.serviceTime!.hour,
          minute: _source!.serviceTime!.minute,
        );

  late String _type = _source?.serviceType ?? 'sunday_mass';
  List<ProgrammeItem> _items = [];
  List<ChoirSong> _songs = [];
  bool _loading = true;
  bool _saving = false;
  int _newIds = 0;

  bool get _editing => widget.programme != null;

  /// The programme the fields start from: the one being edited, or the one
  /// being copied.
  ServiceProgramme? get _source => widget.programme ?? widget.copyFrom;

  /// A copy falls on the same weekday, a week after the original or the next
  /// one still ahead.
  DateTime _copiedDate() {
    final from = widget.copyFrom?.serviceDate;
    if (from == null) return _nextSunday();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var d = DateTime(from.year, from.month, from.day + 7);
    while (d.isBefore(today)) {
      d = DateTime(d.year, d.month, d.day + 7);
    }
    return d;
  }

  bool get _canManage {
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.manageEvents, widget.choirId) ||
        perms.can(ChoirPermission.manageRehearsals, widget.choirId);
  }

  static DateTime _nextSunday() {
    final now = DateTime.now();
    final days = (DateTime.sunday - now.weekday) % 7;
    return DateTime(now.year, now.month, now.day + (days == 0 ? 7 : days));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_title, _venue, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final songs = await _service.songs(widget.choirId);
    final source = _source;
    final items = source == null
        ? <ProgrammeItem>[]
        : await _service.items(source.id);
    if (!mounted) return;
    setState(() {
      _songs = [
        for (final s in songs)
          if (!s.archived) s,
      ];
      _items = _editing
          ? items
          : widget.copyFrom != null
          ? [
              // New parts of the new programme, with the same songs.
              for (var i = 0; i < items.length; i++)
                items[i].copyWith(position: i).withNewId('copy-$i'),
            ]
          : standardProgrammeItems();
      if (!_editing && _title.text.isEmpty) {
        _title.text = context.tr('st_$_type');
      }
      _loading = false;
    });
    if (widget.copyFrom != null) {
      Helpers.showSuccessSnackbar(context.tr('pgCopied'));
    }
  }

  ServiceProgramme get _current => ServiceProgramme(
    id: widget.programme?.id ?? '',
    choirId: widget.choirId,
    title: _title.text,
    serviceDate: _date,
    serviceTime: _time == null
        ? null
        : (hour: _time!.hour, minute: _time!.minute),
    venue: _venue.text,
    notes: _notes.text,
    serviceType: _type,
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = context.read<AuthController>().currentUser?.id ?? '';
    setState(() => _saving = true);
    final id = await _service.saveProgramme(_current, createdBy: me);
    final ok = id != null && await _service.saveItems(id, renumbered(_items));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('evSaved'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('olDelete')),
        content: Text(_title.text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('olDelete')),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final ok = await _service.deleteProgramme(widget.programme!.id);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  // ------------------------------------------------------------ the parts
  Future<void> _editItem([ProgrammeItem? existing]) async {
    // Each part and each song appears once in a programme ("other" can repeat).
    final others = [
      for (final i in _items)
        if (i.id != existing?.id) i,
    ];
    final usedParts = {
      for (final i in others)
        if (i.part != 'other') i.part,
    };
    final usedSongIds = {
      for (final i in others)
        for (final song in i.songs)
          if (song.songId != null) song.songId,
    };
    final usedTitles = {
      for (final i in others)
        for (final song in i.songs) song.title.trim().toLowerCase(),
    };
    String? error;
    var part =
        existing?.part ??
        [
          ...standardMassOrder,
          ...massParts,
        ].firstWhere((p) => !usedParts.contains(p), orElse: () => 'other');
    // A part can have several songs; the entry fields below add one at a time.
    final songsList = [...?existing?.songs];
    final entry = TextEditingController();
    final entryFocus = FocusNode();
    final leader = TextEditingController(text: existing?.leader ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');
    final composer = TextEditingController();
    final songKey = TextEditingController();
    String? pickedId;

    // Adds what is in the entry fields as a song; sets [error] and adds
    // nothing when the song is already used here or in another part.
    void addEntry() {
      final t = entry.text.trim();
      if (t.isEmpty) return;
      final lower = t.toLowerCase();
      if (usedTitles.contains(lower) ||
          songsList.any((x) => x.title.trim().toLowerCase() == lower) ||
          (pickedId != null &&
              (usedSongIds.contains(pickedId) ||
                  songsList.any((x) => x.songId == pickedId)))) {
        error = context.tr('pgSongTaken');
        return;
      }
      songsList.add(
        ProgrammeSong(
          songId: pickedId,
          title: t,
          composer: composer.text.trim(),
          musicalKey: songKey.text.trim(),
        ),
      );
      entry.clear();
      composer.clear();
      songKey.clear();
      pickedId = null;
      error = null;
    }

    var removed = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header: which part this is.
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 18, 8, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primary,
                        AppColors.primary.withValues(alpha: 0.75),
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.music_note_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              existing == null
                                  ? context.tr('pgAddPart')
                                  : context.tr('pgEditPart'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              massPartLabel(context, part),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.pop(dialogContext, false),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: part,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.tr('olPart'),
                            prefixIcon: const Icon(Icons.church_outlined),
                          ),
                          items: [
                            for (final p in massParts)
                              if (!usedParts.contains(p) || p == existing?.part)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(massPartLabel(context, p)),
                                ),
                          ],
                          onChanged: (v) => setState(() => part = v ?? part),
                        ),
                        const SizedBox(height: 16),
                        if (songsList.isNotEmpty) ...[
                          for (var n = 0; n < songsList.length; n++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 11,
                                    backgroundColor: AppColors.primary
                                        .withValues(alpha: 0.15),
                                    child: Text(
                                      '${n + 1}',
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          songsList[n].title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (songsList[n].composer.isNotEmpty ||
                                            songsList[n].musicalKey.isNotEmpty)
                                          Text(
                                            [
                                              if (songsList[n]
                                                  .composer
                                                  .isNotEmpty)
                                                songsList[n].composer,
                                              if (songsList[n]
                                                  .musicalKey
                                                  .isNotEmpty)
                                                songsList[n].musicalKey,
                                            ].join('  ·  '),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.gray500,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () =>
                                        setState(() => songsList.removeAt(n)),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 8),
                        ],
                        Autocomplete<ChoirSong>(
                          textEditingController: entry,
                          focusNode: entryFocus,
                          displayStringForOption: (s) => s.title,
                          optionsBuilder: (value) {
                            final q = value.text.trim().toLowerCase();
                            // Songs for this part first, then the rest.
                            final matches =
                                [
                                  for (final s in _songs)
                                    if (!usedSongIds.contains(s.id) &&
                                        !usedTitles.contains(
                                          s.title.toLowerCase(),
                                        ) &&
                                        !songsList.any(
                                          (x) =>
                                              x.songId == s.id ||
                                              x.title.toLowerCase() ==
                                                  s.title.toLowerCase(),
                                        ) &&
                                        (q.isEmpty ||
                                            s.title.toLowerCase().contains(q)))
                                      s,
                                ]..sort((a, b) {
                                  final ap = a.category == part ? 0 : 1;
                                  final bp = b.category == part ? 0 : 1;
                                  return ap != bp
                                      ? ap - bp
                                      : a.title.compareTo(b.title);
                                });
                            return matches.take(8);
                          },
                          optionsViewBuilder: (context, onSelected, options) =>
                              Align(
                                alignment: Alignment.topLeft,
                                child: Material(
                                  elevation: 4,
                                  borderRadius: BorderRadius.circular(12),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 240,
                                      maxWidth: 420,
                                    ),
                                    child: ListView(
                                      padding: EdgeInsets.zero,
                                      shrinkWrap: true,
                                      children: [
                                        for (final o in options)
                                          ListTile(
                                            dense: true,
                                            title: Text(o.title),
                                            subtitle: Text(
                                              [
                                                massPartLabel(
                                                  context,
                                                  o.category,
                                                ),
                                                if (o.composer.isNotEmpty)
                                                  o.composer,
                                              ].join('  ·  '),
                                            ),
                                            onTap: () => onSelected(o),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          // Picking a song from Our List adds it straight away.
                          onSelected: (s) {
                            entry.text = s.title;
                            pickedId = s.id;
                            composer.text = s.composer;
                            songKey.text = s.musicalKey;
                            addEntry();
                            setState(() {});
                          },
                          fieldViewBuilder: (context, controller, focus, submit) {
                            return TextField(
                              controller: controller,
                              focusNode: focus,
                              onChanged: (v) {
                                // Typing by hand: it is no longer a list song.
                                pickedId = null;
                                if (error != null) setState(() => error = null);
                              },
                              onSubmitted: (_) => setState(addEntry),
                              decoration: InputDecoration(
                                labelText: context.tr('olAddSong'),
                                helperText: context.tr('pgSongHelp'),
                                prefixIcon: const Icon(
                                  Icons.music_note_outlined,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: composer,
                                textCapitalization: TextCapitalization.words,
                                decoration: InputDecoration(
                                  labelText: context.tr('olComposer'),
                                  prefixIcon: const Icon(Icons.person_outline),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('key-${songKey.text}'),
                                initialValue: songKey.text.trim(),
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: context.tr('olKey'),
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: '',
                                    child: Text(context.tr('olKeyNone')),
                                  ),
                                  for (final k in {
                                    ...musicalKeys,
                                    if (songKey.text.trim().isNotEmpty)
                                      songKey.text.trim(),
                                  })
                                    DropdownMenuItem(value: k, child: Text(k)),
                                ],
                                onChanged: (v) => songKey.text = v ?? '',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: () => setState(addEntry),
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(context.tr('pgAddSongBtn')),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: leader,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: context.tr('pgLeader'),
                            prefixIcon: const Icon(Icons.mic_none),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: notes,
                          decoration: InputDecoration(
                            labelText: context.tr('cmNote'),
                            prefixIcon: const Icon(Icons.notes_outlined),
                          ),
                        ),
                        if (error != null)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 14),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  size: 18,
                                  color: AppColors.error,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    error!,
                                    style: const TextStyle(
                                      color: AppColors.error,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 14),
                  child: Row(
                    children: [
                      if (existing != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.error,
                          ),
                          onPressed: () {
                            removed = true;
                            Navigator.pop(dialogContext, false);
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: Text(context.tr('olDelete')),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: Text(context.tr('cancel')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          // A song typed but not yet added is added now.
                          if (entry.text.trim().isNotEmpty) {
                            addEntry();
                            if (error != null) {
                              setState(() {});
                              return;
                            }
                          }
                          Navigator.pop(dialogContext, true);
                        },
                        icon: const Icon(Icons.check, size: 18),
                        label: Text(context.tr('evSave')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final result = ProgrammeItem(
      id: existing?.id ?? 'new-${_newIds++}',
      programmeId: widget.programme?.id ?? '',
      position: existing?.position ?? _items.length,
      part: part,
      songs: songsList,
      leader: leader.text.trim(),
      notes: notes.text.trim(),
    );
    entry.dispose();
    entryFocus.dispose();
    leader.dispose();
    notes.dispose();
    composer.dispose();
    songKey.dispose();
    if (removed && existing != null) {
      setState(
        () => _items = renumbered([
          for (final i in _items)
            if (i.id != existing.id) i,
        ]),
      );
      return;
    }
    if (ok != true) return;
    setState(() {
      if (existing == null) {
        _items = [..._items, result];
      } else {
        _items = [for (final i in _items) i.id == existing.id ? result : i];
      }
    });
  }

  // -------------------------------------------------------------- export
  String get _fileBase =>
      '${fileSafe(_title.text.isEmpty ? 'programme' : _title.text)}-${DateFormat('yyyy-MM-dd').format(_date)}';

  List<String> get _details => [
    DateFormat('EEEE d MMMM yyyy').format(_date),
    _time == null ? '' : _time!.format(context),
    _venue.text.trim(),
  ];

  List<List<String>> _table() => programmeToRows(
    _items,
    partLabel: (k) => massPartLabel(context, k),
    headers: [
      context.tr('pgCategory'),
      context.tr('pgSong'),
      context.tr('olComposer'),
      context.tr('olKey'),
    ],
    leaderHeader: context.tr('pgLeader'),
    notesHeader: context.tr('cmNote'),
  );

  /// Sends the programme as a message: to WhatsApp or email, or copied as
  /// text to paste anywhere.
  Future<void> _share(String how) async {
    final text = programmeMessage(
      choirName: widget.choirName,
      title: _title.text.trim().isEmpty
          ? context.tr('pgProgramme')
          : _title.text.trim(),
      details: _details,
      items: _items,
      partLabel: (k) => massPartLabel(context, k),
      notes: _notes.text,
      leaderLabel: context.tr('pgLeader'),
    );
    if (how == 'copy') {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) Helpers.showSuccessSnackbar(context.tr('pgTextCopied'));
      return;
    }
    final encoded = Uri.encodeComponent(text);
    final uri = how == 'whatsapp'
        ? Uri.parse('https://wa.me/?text=$encoded')
        : Uri.parse(
            'mailto:?subject=${Uri.encodeComponent(_title.text.trim())}&body=$encoded',
          );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      Helpers.showErrorSnackbar(context.tr('pgShareFailed'));
    }
  }

  /// The programme as it will print, with the export buttons underneath.
  Future<void> _preview() async {
    final table = _table();
    final heading =
        '${_title.text.trim().isEmpty ? context.tr('pgProgramme') : _title.text.trim()} – ${context.tr('pgPreview')}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(heading),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _details.where((d) => d.isNotEmpty).join('   |   '),
                        style: const TextStyle(color: AppColors.gray500),
                      ),
                    ),
                    if (widget.logoUrl != null && widget.logoUrl!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Image.network(
                          widget.logoUrl!,
                          height: 48,
                          width: 48,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Table(
                  columnWidths: const {0: FlexColumnWidth(2.2)},
                  border: const TableBorder(
                    horizontalInside: BorderSide(color: AppColors.gray200),
                  ),
                  children: [
                    for (var r = 0; r < table.length; r++)
                      TableRow(
                        decoration: r == 0
                            ? BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.08,
                                ),
                              )
                            : null,
                        children: [
                          for (final cell in table[r])
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 6,
                              ),
                              child: Text(
                                cell.isEmpty && r > 0 ? '—' : cell,
                                style: TextStyle(
                                  fontWeight: r == 0
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontSize: 13,
                                  color: cell.isEmpty && r > 0
                                      ? AppColors.gray400
                                      : AppColors.gray800,
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          OutlinedButton(
            onPressed: () => _export('xlsx'),
            child: const Text('Excel'),
          ),
          OutlinedButton(
            onPressed: () => _export('csv'),
            child: const Text('CSV'),
          ),
          FilledButton(
            onPressed: () => _export('pdf'),
            child: const Text('PDF'),
          ),
        ],
      ),
    );
  }

  Future<void> _export(String format) async {
    final table = _table();
    final export = ExportService();
    String? saved;
    if (format == 'pdf') {
      saved = await export.saveBytes(
        await buildProgrammePdf(
          choirName: widget.choirName,
          title: _title.text.trim().isEmpty
              ? context.tr('pgProgramme')
              : _title.text.trim(),
          details: _details,
          notes: _notes.text,
          rows: table,
          logo: await fetchLogoBytes(widget.logoUrl),
        ),
        '$_fileBase.pdf',
      );
    } else {
      // The service details go above the table.
      final rows = [
        [_title.text.trim()],
        [_details.where((d) => d.isNotEmpty).join('   |   ')],
        const <String>[],
        ...table,
      ];
      saved = format == 'xlsx'
          ? await export.saveBytes(
              encodeXlsx(
                context.tr('pgProgramme'),
                rows,
                headerRow: 3,
                groupFirstColumn: true,
              ),
              '$_fileBase.xlsx',
            )
          : await export.saveBytes(
              Uint8List.fromList(utf8.encode(buildCsv(rows))),
              '$_fileBase.csv',
            );
    }
    if (!mounted) return;
    if (saved == null) Helpers.showErrorSnackbar(context.tr('fileSaveFailed'));
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final canManage = _canManage;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing ? context.tr('pgProgramme') : context.tr('pgNewProgramme'),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: context.tr('pgShare'),
            icon: const Icon(Icons.share_outlined),
            onSelected: _share,
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'whatsapp',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.chat_outlined),
                  title: Text('WhatsApp'),
                ),
              ),
              PopupMenuItem(
                value: 'email',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.mail_outline),
                  title: Text(context.tr('pgShareEmail')),
                ),
              ),
              PopupMenuItem(
                value: 'copy',
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.copy_all_outlined),
                  title: Text(context.tr('pgShareCopy')),
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: context.tr('pgPreview'),
            icon: const Icon(Icons.visibility_outlined),
            onPressed: _preview,
          ),
          PopupMenuButton<String>(
            tooltip: context.tr('olExport'),
            icon: const Icon(Icons.download),
            onSelected: _export,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'pdf',
                child: Text(context.tr('olExportPdf')),
              ),
              PopupMenuItem(
                value: 'xlsx',
                child: Text(context.tr('olExportExcel')),
              ),
              PopupMenuItem(
                value: 'csv',
                child: Text(context.tr('olExportCsv')),
              ),
            ],
          ),
          if (_editing && canManage)
            IconButton(
              tooltip: context.tr('pgCopy'),
              icon: const Icon(Icons.copy_outlined),
              onPressed: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => ProgrammeScreen(
                      choirId: widget.choirId,
                      choirName: widget.choirName,
                      logoUrl: widget.logoUrl,
                      copyFrom: widget.programme,
                    ),
                  ),
                );
                if (saved == true && context.mounted) {
                  Navigator.of(context).pop(true);
                }
              },
            ),
          if (_editing && canManage)
            IconButton(
              tooltip: context.tr('olDelete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      HeroHeader(
                        icon: Icons.church_rounded,
                        title: _title.text.trim().isEmpty
                            ? context.tr('pgNewProgramme')
                            : _title.text.trim(),
                        subtitle: _details
                            .where((d) => d.isNotEmpty)
                            .join('  ·  '),
                        stats: [
                          HeroStat('${_items.length}', context.tr('pgParts')),
                          HeroStat(
                            '${_items.fold<int>(0, (n, i) => n + i.songs.length)}',
                            context.tr('olSongs'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      FormSection(
                        title: context.tr('pgSecService'),
                        icon: Icons.event_note_outlined,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: _type,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: context.tr('pgServiceType'),
                              prefixIcon: const Icon(Icons.church_outlined),
                            ),
                            items: [
                              for (final t in serviceTypes)
                                DropdownMenuItem(
                                  value: t,
                                  child: Text(context.tr('st_$t')),
                                ),
                            ],
                            onChanged: !canManage
                                ? null
                                : (v) => setState(() {
                                    final old = context.tr('st_$_type');
                                    _type = v ?? _type;
                                    // Keep a name the user typed; replace the automatic one.
                                    if (_title.text.trim().isEmpty ||
                                        _title.text.trim() == old) {
                                      _title.text = context.tr('st_$_type');
                                    }
                                  }),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _title,
                            enabled: canManage,
                            onChanged: (_) => setState(() {}),
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              labelText: context.tr('pgServiceName'),
                              hintText: context.tr('pgServiceHint'),
                            ),
                            validator: (v) => (v ?? '').trim().isEmpty
                                ? context.tr('evTitleRequired')
                                : null,
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: PickerField(
                                  label: context.tr('pgDate'),
                                  value: DateFormat(
                                    'EEE d MMM yyyy',
                                  ).format(_date),
                                  onTap: !canManage
                                      ? () {}
                                      : () async {
                                          final d = await showDatePicker(
                                            context: context,
                                            initialDate: _date,
                                            firstDate: DateTime(2020),
                                            lastDate: DateTime(2100),
                                          );
                                          if (d != null) {
                                            setState(() => _date = d);
                                          }
                                        },
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: PickerField(
                                  label: context.tr('pgTime'),
                                  icon: Icons.schedule,
                                  value: _time == null
                                      ? '—'
                                      : _time!.format(context),
                                  onClear: _time == null || !canManage
                                      ? null
                                      : () => setState(() => _time = null),
                                  onTap: !canManage
                                      ? () {}
                                      : () async {
                                          final t = await showTimePicker(
                                            context: context,
                                            initialTime:
                                                _time ??
                                                const TimeOfDay(
                                                  hour: 9,
                                                  minute: 0,
                                                ),
                                          );
                                          if (t != null) {
                                            setState(() => _time = t);
                                          }
                                        },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _venue,
                            enabled: canManage,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: context.tr('evVenue'),
                              prefixIcon: const Icon(Icons.place_outlined),
                            ),
                          ),
                        ],
                      ),
                      FormSection(
                        title: context.tr('pgSecOrder'),
                        icon: Icons.format_list_numbered,
                        children: [
                          if (_items.isEmpty)
                            EmptyState(
                              icon: Icons.queue_music_outlined,
                              text: context.tr('pgNoParts'),
                            ),
                          ReorderableListView(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            onReorder: !canManage
                                ? (_, _) {}
                                : (from, to) => setState(() {
                                    final list = [..._items];
                                    final moved = list.removeAt(from);
                                    list.insert(to > from ? to - 1 : to, moved);
                                    _items = renumbered(list);
                                  }),
                            children: [
                              for (var i = 0; i < _items.length; i++)
                                _ItemRow(
                                  key: ValueKey(_items[i].id),
                                  index: i,
                                  item: _items[i],
                                  canManage: canManage,
                                  onEdit: () => _editItem(_items[i]),
                                  onDelete: () => setState(
                                    () => _items = renumbered([
                                      for (final o in _items)
                                        if (o.id != _items[i].id) o,
                                    ]),
                                  ),
                                ),
                            ],
                          ),
                          if (canManage)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => _editItem(),
                                icon: const Icon(Icons.add),
                                label: Text(context.tr('pgAddPart')),
                              ),
                            ),
                        ],
                      ),
                      FormSection(
                        title: context.tr('cmNote'),
                        icon: Icons.notes_outlined,
                        children: [
                          TextFormField(
                            controller: _notes,
                            enabled: canManage,
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              hintText: context.tr('pgNotesHint'),
                              alignLabelWithHint: true,
                            ),
                          ),
                        ],
                      ),
                      if (canManage) ...[
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check),
                            label: Text(context.tr('evSave')),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.index,
    required this.item,
    required this.canManage,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final ProgrammeItem item;
  final bool canManage;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (canManage)
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(Icons.drag_indicator, color: AppColors.gray400),
              ),
            ),
          CircleAvatar(
            radius: 13,
            backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                fontSize: 12,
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
                  massPartLabel(context, item.part),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                if (item.songs.isEmpty)
                  const Text(
                    '—',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                for (final song in item.songs)
                  Text(
                    [
                      song.title,
                      if (song.composer.isNotEmpty) song.composer,
                      if (song.musicalKey.isNotEmpty) song.musicalKey,
                    ].join('  ·  '),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                if (item.leader.isNotEmpty || item.notes.isNotEmpty)
                  Text(
                    [
                      if (item.leader.isNotEmpty) item.leader,
                      if (item.notes.isNotEmpty) item.notes,
                    ].join('  ·  '),
                    style: const TextStyle(
                      color: AppColors.gray500,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (canManage) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: onDelete,
            ),
          ],
        ],
      ),
    );
  }
}
