import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/repertoire_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/music_labels.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// Add or change a song in the choir's own list.
class SongFormScreen extends StatefulWidget {
  const SongFormScreen({super.key, required this.choirId, this.song});

  final String choirId;
  final ChoirSong? song;

  @override
  State<SongFormScreen> createState() => _SongFormScreenState();
}

class _SongFormScreenState extends State<SongFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.song?.title ?? '');
  late final _composer = TextEditingController(
    text: widget.song?.composer ?? '',
  );
  late final _language = TextEditingController(
    text: widget.song?.language ?? '',
  );
  late final _key = TextEditingController(text: widget.song?.musicalKey ?? '');
  late final _rhythm = TextEditingController(text: widget.song?.rhythm ?? '');
  late String _category = widget.song?.category ?? 'other';
  bool _saving = false;

  bool get _editing => widget.song != null;

  @override
  void dispose() {
    for (final c in [_title, _composer, _language, _key, _rhythm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = context.read<AuthController>().currentUser?.id ?? '';
    setState(() => _saving = true);
    final error = await RepertoireService().saveSong(
      ChoirSong(
        id: widget.song?.id ?? '',
        choirId: widget.choirId,
        title: _title.text,
        composer: _composer.text,
        category: _category,
        language: _language.text,
        musicalKey: _key.text,
        rhythm: _rhythm.text,
      ),
      createdBy: me,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error == null) {
      Helpers.showSuccessSnackbar(context.tr('evSaved'));
      Navigator.of(context).pop(true);
    } else if (error == 'duplicate') {
      Helpers.showErrorSnackbar(context.tr('olDuplicate'));
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('olDelete')),
        content: Text(widget.song!.title),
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
    final ok = await RepertoireService().deleteSong(widget.song!.id);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing ? context.tr('olEditSong') : context.tr('olAddSong'),
        ),
        actions: [
          if (_editing)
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
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                HeroHeader(
                  icon: Icons.music_note_rounded,
                  title: _title.text.trim().isEmpty
                      ? context.tr('olAddSong')
                      : _title.text.trim(),
                  subtitle: _composer.text.trim().isEmpty
                      ? context.tr('olFormSubtitle')
                      : _composer.text.trim(),
                  stats: [
                    HeroStat(
                      massPartLabel(context, _category),
                      context.tr('olPart'),
                    ),
                    HeroStat(
                      _key.text.trim().isEmpty ? '—' : _key.text.trim(),
                      context.tr('olKey'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('olSecSong'),
                  icon: Icons.edit_outlined,
                  children: [
                    TextFormField(
                      controller: _title,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.tr('olTitle'),
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? context.tr('evTitleRequired')
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _composer,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.tr('olComposer'),
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('olPart'),
                  icon: Icons.church_outlined,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final part in massParts)
                          ChoiceChip(
                            label: Text(massPartLabel(context, part)),
                            selected: _category == part,
                            onSelected: (_) => setState(() => _category = part),
                          ),
                      ],
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('olSecDetails'),
                  icon: Icons.tune_outlined,
                  children: [
                    TextFormField(
                      controller: _language,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.tr('olLanguage'),
                        prefixIcon: const Icon(Icons.translate),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final l in const ['Swahili', 'English', 'Latin'])
                          ActionChip(
                            label: Text(l),
                            onPressed: () => setState(() => _language.text = l),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _key.text.trim().isEmpty
                          ? ''
                          : _key.text.trim(),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.tr('olKey'),
                        prefixIcon: const Icon(Icons.piano_outlined),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(context.tr('olKeyNone')),
                        ),
                        for (final k in {
                          ...musicalKeys,
                          if (_key.text.trim().isNotEmpty) _key.text.trim(),
                        })
                          DropdownMenuItem(value: k, child: Text(k)),
                      ],
                      onChanged: (v) => setState(() => _key.text = v ?? ''),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _rhythm,
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? context.tr('olRhythmRequired')
                          : null,
                      decoration: InputDecoration(
                        labelText: context.tr('olRhythm'),
                        hintText: '2/4, 3/8, 4/4',
                        prefixIcon: const Icon(Icons.graphic_eq),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final r in const ['2/4', '3/8', '4/4', '6/8'])
                          ActionChip(
                            label: Text(r),
                            onPressed: () => setState(() => _rhythm.text = r),
                          ),
                      ],
                    ),
                  ],
                ),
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
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
