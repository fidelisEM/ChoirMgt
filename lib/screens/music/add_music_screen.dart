import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import '../../controllers/music_controller.dart';
import '../../models/music_model.dart';
import '../../services/music_service.dart';
import '../../theme/music_library_theme.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/page_column.dart';

/// Opens the add/edit song form: a centered modal on wide screens (so the
/// sidebar/header stay visible behind it, matching the rest of the Music
/// Library's "modal, not full takeover" feel), or a full page on narrow
/// screens where there's no room for modal chrome around a form this long.
Future<void> openMusicForm(BuildContext context, {MusicModel? music}) async {
  if (ResponsiveUtils.isDesktop(context)) {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.all(32),
        child: SizedBox(
          width: 680,
          height: MediaQuery.of(context).size.height * 0.85,
          child: AddMusicScreen(music: music),
        ),
      ),
    );
    return;
  }

  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => AddMusicScreen(music: music)),
  );
}

class AddMusicScreen extends StatefulWidget {
  // For editing existing music

  const AddMusicScreen({super.key, this.music});
  final MusicModel? music;

  @override
  State<AddMusicScreen> createState() => _AddMusicScreenState();
}

class _AddMusicScreenState extends State<AddMusicScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _artistController = TextEditingController();
  final _composerController = TextEditingController();
  final _authorController = TextEditingController();
  final _lyricsController = TextEditingController();
  final _musicNotesController = TextEditingController();
  final _audioUrlController = TextEditingController();
  final _videoUrlController = TextEditingController();
  final _sheetMusicUrlController = TextEditingController();
  final _languageController = TextEditingController();
  final _durationController = TextEditingController();
  final _sourceWebsiteController = TextEditingController();
  final _tagsController = TextEditingController();
  final _musicalKeyController = TextEditingController();
  final _tempoController = TextEditingController();
  final _seasonController = TextEditingController();
  final _voicePartController = TextEditingController();

  MusicCategory _selectedCategory = MusicCategory.swahili;
  MusicDifficulty _selectedDifficulty = MusicDifficulty.beginner;
  bool _isPublic = true;
  bool _isLoading = false;
  Uint8List? _selectedPdfBytes;
  String? _selectedPdfName;
  Uint8List? _selectedMidiBytes;
  String? _selectedMidiName;

  @override
  void initState() {
    super.initState();
    if (widget.music != null) {
      _loadExistingMusicData();
    } else {
      _languageController.text = 'Swahili'; // Default language
    }
  }

  void _loadExistingMusicData() {
    final music = widget.music!;
    _titleController.text = music.title;
    _artistController.text = music.artist;
    _composerController.text = music.composer;
    _authorController.text = music.author ?? '';
    _lyricsController.text = music.lyrics;
    _musicNotesController.text = music.musicNotes;
    _audioUrlController.text = music.audioUrl ?? '';
    _videoUrlController.text = music.videoUrl ?? '';
    _sheetMusicUrlController.text = music.sheetMusicUrl ?? '';
    _languageController.text = music.language;
    _durationController.text = music.duration.toString();
    _sourceWebsiteController.text = music.sourceWebsite ?? '';
    _tagsController.text = music.tags.join(', ');
    _musicalKeyController.text = music.musicalKey ?? '';
    _tempoController.text = music.tempo?.toString() ?? '';
    _seasonController.text = music.season ?? '';
    _voicePartController.text = music.voicePart ?? '';
    _selectedCategory = music.category;
    _selectedDifficulty = music.difficulty;
    _isPublic = music.isPublic;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _composerController.dispose();
    _authorController.dispose();
    _lyricsController.dispose();
    _musicNotesController.dispose();
    _audioUrlController.dispose();
    _videoUrlController.dispose();
    _sheetMusicUrlController.dispose();
    _languageController.dispose();
    _durationController.dispose();
    _sourceWebsiteController.dispose();
    _tagsController.dispose();
    _musicalKeyController.dispose();
    _tempoController.dispose();
    _seasonController.dispose();
    _voicePartController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MusicLibraryColors.background,
      appBar: AppBar(
        backgroundColor: MusicLibraryColors.card,
        foregroundColor: MusicLibraryColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.music != null
              ? context.tr('musicEditSong')
              : context.tr('musicAddNewSong'),
          style: mlText(size: 17, weight: FontWeight.w700),
        ),
        actions: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: MusicLibraryColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: _saveMusic,
                child: Text(
                  widget.music != null
                      ? context.tr('update')
                      : context.tr('save'),
                ),
              ),
            ),
        ],
      ),
      body: PageColumn(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBasicInfoSection(),
                const SizedBox(height: 16),
                _buildMusicalDetailsSection(),
                const SizedBox(height: 16),
                _buildCategorySection(),
                const SizedBox(height: 16),
                _buildContentSection(),
                const SizedBox(height: 16),
                _buildMediaSection(),
                const SizedBox(height: 16),
                _buildSettingsSection(),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: mlText(size: 15, weight: FontWeight.w700)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration({String? label, String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: mlText(size: 13, color: MusicLibraryColors.textSecondary),
      hintStyle: mlText(size: 13, color: MusicLibraryColors.textSecondary),
      filled: true,
      fillColor: MusicLibraryColors.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: MusicLibraryColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: MusicLibraryColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(
          color: MusicLibraryColors.primary,
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Widget _buildBasicInfoSection() {
    return _sectionCard(context.tr('musicBasicInformation'), [
      TextFormField(
        controller: _titleController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicTitle'),
          hint: context.tr('musicEnterMusicTitle'),
        ),
        validator: (value) => (value?.isEmpty ?? true)
            ? context.tr('musicPleaseEnterTitle')
            : null,
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _artistController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicArtist'),
          hint: context.tr('musicEnterArtistName'),
        ),
        validator: (value) => (value?.isEmpty ?? true)
            ? context.tr('musicPleaseEnterArtistName')
            : null,
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: _composerController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(label: context.tr('musicComposer')),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _authorController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicAuthorIfDifferent'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: _languageController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicLanguage'),
                hint: context.tr('musicLanguageHintExample'),
              ),
              validator: (value) => (value?.isEmpty ?? true)
                  ? context.tr('musicPleaseEnterLanguage')
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _durationController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicDurationSeconds'),
                hint: context.tr('musicDurationHintExample'),
              ),
              keyboardType: TextInputType.number,
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _buildMusicalDetailsSection() {
    return _sectionCard(context.tr('musicMusicalDetails'), [
      Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: _musicalKeyController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicKey'),
                hint: context.tr('musicKeyHintExample'),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _tempoController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicTempoBpm'),
                hint: context.tr('musicTempoHintExample'),
              ),
              keyboardType: TextInputType.number,
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: TextFormField(
              controller: _seasonController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicSeason'),
                hint: context.tr('musicSeasonHintExample'),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _voicePartController,
              style: mlText(size: 14),
              decoration: _fieldDecoration(
                label: context.tr('musicVoicePart'),
                hint: context.tr('musicVoicePartHintExample'),
              ),
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _buildCategorySection() {
    return _sectionCard(context.tr('musicCategoryAndDifficulty'), [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('musicCategory'),
                  style: mlText(size: 13, weight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<MusicCategory>(
                  initialValue: _selectedCategory,
                  style: mlText(
                    size: 13,
                    color: MusicLibraryColors.textPrimary,
                  ),
                  decoration: _fieldDecoration(),
                  items: MusicCategory.values.map((category) {
                    return DropdownMenuItem(
                      value: category,
                      child: Text(
                        category.toString().split('.').last.toUpperCase(),
                      ),
                    );
                  }).toList(),
                  onChanged: (category) =>
                      setState(() => _selectedCategory = category!),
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
                  context.tr('musicDifficulty'),
                  style: mlText(size: 13, weight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<MusicDifficulty>(
                  initialValue: _selectedDifficulty,
                  style: mlText(
                    size: 13,
                    color: MusicLibraryColors.textPrimary,
                  ),
                  decoration: _fieldDecoration(),
                  items: MusicDifficulty.values.map((difficulty) {
                    return DropdownMenuItem(
                      value: difficulty,
                      child: Text(
                        difficulty.toString().split('.').last.toUpperCase(),
                      ),
                    );
                  }).toList(),
                  onChanged: (difficulty) =>
                      setState(() => _selectedDifficulty = difficulty!),
                ),
              ],
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _buildContentSection() {
    return _sectionCard(context.tr('musicLyricsAndMusicNotes'), [
      TextFormField(
        controller: _lyricsController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicLyricsOptional'),
          hint: context.tr('musicEnterSongLyricsHint'),
        ),
        maxLines: 8,
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _musicNotesController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicMusicNotes'),
          hint: context.tr('musicEnterChordProgressionsHint'),
        ),
        maxLines: 6,
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _tagsController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicTagsCommaSeparated'),
          hint: context.tr('musicTagsHintExample'),
        ),
      ),
    ]);
  }

  Widget _buildMediaSection() {
    return _sectionCard(context.tr('musicMediaResources'), [
      TextFormField(
        controller: _audioUrlController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicAudioUrlOptional'),
          hint: 'https://example.com/audio.mp3',
        ),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _videoUrlController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicVideoUrlOptional'),
          hint: 'https://youtube.com/watch?v=...',
        ),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _sheetMusicUrlController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicSheetMusicUrlOptional'),
          hint: 'https://example.com/sheet-music.pdf',
        ),
      ),
      const SizedBox(height: 10),
      _filePickerRow(
        label: _selectedPdfName ?? context.tr('musicUploadSheetMusicPdf'),
        icon: Icons.picture_as_pdf_outlined,
        fileName: _selectedPdfName,
        onPick: _pickSheetMusicPdf,
        onClear: () => setState(() {
          _selectedPdfBytes = null;
          _selectedPdfName = null;
        }),
      ),
      const SizedBox(height: 12),
      _filePickerRow(
        label: _selectedMidiName ?? context.tr('musicUploadMidiFile'),
        icon: Icons.piano_outlined,
        fileName: _selectedMidiName,
        onPick: _pickMidiFile,
        onClear: () => setState(() {
          _selectedMidiBytes = null;
          _selectedMidiName = null;
        }),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _sourceWebsiteController,
        style: mlText(size: 14),
        decoration: _fieldDecoration(
          label: context.tr('musicSourceWebsiteOptional'),
          hint: context.tr('musicSourceWebsiteHint'),
        ),
      ),
    ]);
  }

  Widget _filePickerRow({
    required String label,
    required IconData icon,
    required String? fileName,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: MusicLibraryColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              foregroundColor: MusicLibraryColors.textPrimary,
            ),
            onPressed: _isLoading ? null : onPick,
            icon: Icon(icon, size: 18),
            label: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: mlText(size: 13),
            ),
          ),
        ),
        if (fileName != null) ...[
          const SizedBox(width: 8),
          IconButton(
            tooltip: context.tr('remove'),
            icon: const Icon(
              Icons.close,
              size: 18,
              color: MusicLibraryColors.textSecondary,
            ),
            onPressed: onClear,
          ),
        ],
      ],
    );
  }

  Widget _buildSettingsSection() {
    return _sectionCard(context.tr('settings'), [
      Material(
        // The section card behind this already paints its own background
        // color, which hides SwitchListTile's ink splashes unless it gets
        // its own Material ancestor to paint against.
        color: Colors.transparent,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            context.tr('musicMakePublic'),
            style: mlText(size: 14, weight: FontWeight.w600),
          ),
          subtitle: Text(
            context.tr('musicOtherUsersCanView'),
            style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
          ),
          value: _isPublic,
          onChanged: (value) => setState(() => _isPublic = value),
          activeThumbColor: MusicLibraryColors.primary,
        ),
      ),
    ]);
  }

  Future<void> _saveMusic() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final duplicate = await MusicService().findDuplicate(
        _titleController.text,
        _composerController.text.trim().isEmpty
            ? _artistController.text
            : _composerController.text,
        excludeId: widget.music?.id,
      );
      if (duplicate != null) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        Helpers.showErrorSnackbar(context.tr('musicDuplicate'));
        return;
      }

      var sheetMusicUrl = _sheetMusicUrlController.text.trim().isEmpty
          ? null
          : _sheetMusicUrlController.text.trim();

      if (_selectedPdfBytes != null && _selectedPdfName != null) {
        sheetMusicUrl = await MusicService().uploadSheetMusicPdf(
          bytes: _selectedPdfBytes!,
          fileName: _selectedPdfName!,
        );
        if (sheetMusicUrl == null) {
          if (!mounted) return;
          throw Exception(context.tr('musicPdfUploadFailed'));
        }
      }

      var midiUrl = widget.music?.midiUrl;
      if (_selectedMidiBytes != null && _selectedMidiName != null) {
        midiUrl = await MusicService().uploadMidiFile(
          bytes: _selectedMidiBytes!,
          fileName: _selectedMidiName!,
        );
        if (midiUrl == null) {
          if (!mounted) return;
          throw Exception(context.tr('musicMidiUploadFailed'));
        }
      }

      final now = DateTime.now();
      final tags = _tagsController.text
          .split(',')
          .map((tag) => tag.trim())
          .where((tag) => tag.isNotEmpty)
          .toList();

      final music = MusicModel(
        id: widget.music?.id ?? '',
        title: _titleController.text.trim(),
        artist: _artistController.text.trim(),
        composer: _composerController.text.trim().isEmpty
            ? _artistController.text.trim()
            : _composerController.text.trim(),
        author: _authorController.text.trim().isEmpty
            ? null
            : _authorController.text.trim(),
        category: _selectedCategory,
        difficulty: _selectedDifficulty,
        lyrics: _lyricsController.text.trim(),
        musicNotes: _musicNotesController.text.trim(),
        audioUrl: _audioUrlController.text.trim().isEmpty
            ? null
            : _audioUrlController.text.trim(),
        videoUrl: _videoUrlController.text.trim().isEmpty
            ? null
            : _videoUrlController.text.trim(),
        sheetMusicUrl: sheetMusicUrl,
        midiUrl: midiUrl,
        tags: tags,
        language: _languageController.text.trim(),
        duration: int.tryParse(_durationController.text) ?? 0,
        createdAt: widget.music?.createdAt ?? now,
        updatedAt: now,
        isPublic: _isPublic,
        sourceWebsite: _sourceWebsiteController.text.trim().isEmpty
            ? null
            : _sourceWebsiteController.text.trim(),
        musicalKey: _musicalKeyController.text.trim().isEmpty
            ? null
            : _musicalKeyController.text.trim(),
        tempo: int.tryParse(_tempoController.text.trim()),
        season: _seasonController.text.trim().isEmpty
            ? null
            : _seasonController.text.trim(),
        voicePart: _voicePartController.text.trim().isEmpty
            ? null
            : _voicePartController.text.trim(),
        isFavorite: widget.music?.isFavorite ?? false,
      );

      if (!mounted) return;
      final musicController = Provider.of<MusicController>(
        context,
        listen: false,
      );
      final success = widget.music != null
          ? await musicController.updateMusic(music)
          : await musicController.addMusic(music);

      if (!mounted) return;
      if (success) {
        Navigator.of(context).pop();
        Get.snackbar(
          context.tr('musicSuccess'),
          widget.music != null
              ? context.tr('musicUpdatedSuccessfully')
              : context.tr('musicAddedSuccessfully'),
          backgroundColor: MusicLibraryColors.success,
          colorText: Colors.white,
        );
      } else {
        Get.snackbar(
          context.tr('error'),
          widget.music != null
              ? context.tr('musicFailedToUpdateMusic')
              : context.tr('musicFailedToAddMusic'),
          backgroundColor: MusicLibraryColors.danger,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      if (!mounted) return;
      Get.snackbar(
        context.tr('error'),
        '${context.tr('musicUnexpectedErrorPrefix')}${e.toString()}',
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _pickSheetMusicPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        throw Exception(context.tr('musicSelectedPdfCouldNotBeRead'));
      }

      if (!mounted) return;
      setState(() {
        _selectedPdfBytes = bytes;
        _selectedPdfName = file.name;
      });
    } catch (e) {
      if (!mounted) return;
      Get.snackbar(
        context.tr('musicPdfSelectionFailed'),
        e.toString().replaceFirst('Exception: ', ''),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    }
  }

  Future<void> _pickMidiFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mid', 'midi'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        throw Exception(context.tr('musicSelectedMidiCouldNotBeRead'));
      }

      if (!mounted) return;
      setState(() {
        _selectedMidiBytes = bytes;
        _selectedMidiName = file.name;
      });
    } catch (e) {
      if (!mounted) return;
      Get.snackbar(
        context.tr('musicMidiSelectionFailed'),
        e.toString().replaceFirst('Exception: ', ''),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    }
  }
}
