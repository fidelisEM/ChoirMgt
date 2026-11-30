import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/feature_flags.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/music_controller.dart';
import '../../models/music_model.dart';
import '../../theme/music_library_theme.dart';
import '../../utils/app_translations.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/pdf_document_viewer.dart';
import 'add_music_screen.dart';
import 'music_web_search_screen.dart';

/// The Music Library page: a filterable, paginated song grid with an
/// inline "selected song" detail panel below it (Overview / Lyrics /
/// Score / MIDI / Files), matching the choir library UX the rest of the
/// app's search/save flow (see [MusicWebSearchScreen]) feeds into.
class MusicListScreen extends StatefulWidget {
  const MusicListScreen({super.key});

  @override
  State<MusicListScreen> createState() => _MusicListScreenState();
}

enum _LibraryTab { all, favorites, recentlyAdded, recentlyOpened }

const _pageSize = 20;
const _recentlyOpenedPrefsKey = 'music_recently_opened_ids';

class _MusicListScreenState extends State<MusicListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final _detailPanelKey = GlobalKey();

  MusicCategory? _category;
  String? _language;
  String? _musicalKey;
  String _sortBy = 'Title A-Z';
  _LibraryTab _tab = _LibraryTab.all;
  int _page = 0;
  MusicModel? _selected;
  int _detailTabIndex = 0;
  List<String> _recentlyOpenedIds = [];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() => _page = 0));
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
    _loadRecentlyOpened();
  }

  Future<void> _loadData() async {
    final controller = Provider.of<MusicController>(context, listen: false);
    await controller.loadPublicMusic();
  }

  Future<void> _loadRecentlyOpened() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _recentlyOpenedIds = prefs.getStringList(_recentlyOpenedPrefsKey) ?? [];
    });
  }

  Future<void> _recordOpened(String musicId) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_recentlyOpenedPrefsKey) ?? [];
    ids.removeWhere((id) => id == musicId);
    ids.insert(0, musicId);
    final trimmed = ids.take(30).toList();
    await prefs.setStringList(_recentlyOpenedPrefsKey, trimmed);
    if (!mounted) return;
    setState(() => _recentlyOpenedIds = trimmed);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MusicModel> _applyFiltersAndSort(List<MusicModel> all) {
    final query = _searchController.text.trim().toLowerCase();
    var list = all.where((m) {
      if (query.isNotEmpty) {
        final haystack = '${m.title} ${m.composer} ${m.artist}'.toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      if (_category != null && m.category != _category) return false;
      if (_language != null && m.language != _language) return false;
      if (_musicalKey != null && m.musicalKey != _musicalKey) return false;
      return true;
    }).toList();

    switch (_tab) {
      case _LibraryTab.favorites:
        list = list.where((m) => m.isFavorite).toList();
      case _LibraryTab.recentlyAdded:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _LibraryTab.recentlyOpened:
        final order = {
          for (var i = 0; i < _recentlyOpenedIds.length; i++)
            _recentlyOpenedIds[i]: i,
        };
        list = list.where((m) => order.containsKey(m.id)).toList()
          ..sort((a, b) => order[a.id]!.compareTo(order[b.id]!));
      case _LibraryTab.all:
        break;
    }

    if (_tab != _LibraryTab.recentlyAdded &&
        _tab != _LibraryTab.recentlyOpened) {
      switch (_sortBy) {
        case 'Newest':
          list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        case 'Composer':
          list.sort(
            (a, b) =>
                a.composer.toLowerCase().compareTo(b.composer.toLowerCase()),
          );
        default: // Title A-Z
          list.sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          );
      }
    }

    return list;
  }

  List<String> _availableKeys(List<MusicModel> all) {
    final keys = <String>{};
    for (final m in all) {
      if (m.musicalKey?.isNotEmpty == true) keys.add(m.musicalKey!);
    }
    return keys.toList()..sort();
  }

  void _selectMusic(MusicModel music) {
    setState(() {
      _selected = music;
      _detailTabIndex = 0;
    });
    _recordOpened(music.id);
    // The panel renders below the grid/pagination, often off the current
    // viewport -- without this, clicking "View Details" looks like it does
    // nothing unless the user happens to scroll down.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _detailPanelKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          alignment: 0.05,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: MusicLibraryColors.backgroundGradient,
      ),
      child: Consumer<MusicController>(
        builder: (context, controller, child) {
          final filtered = _applyFiltersAndSort(controller.allMusic);
          final totalPages = (filtered.length / _pageSize).ceil().clamp(
            1,
            999999,
          );
          if (_page >= totalPages) _page = 0;
          final pageItems = filtered
              .skip(_page * _pageSize)
              .take(_pageSize)
              .toList();

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveUtils.isMobile(context) ? 16 : 32,
              vertical: 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPageHeader(),
                const SizedBox(height: 20),
                _buildStatsRow(controller.allMusic),
                const SizedBox(height: 20),
                _buildFilterPanel(_availableKeys(controller.allMusic)),
                const SizedBox(height: 12),
                _buildFilterTabs(),
                const SizedBox(height: 16),
                if (controller.isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (controller.errorMessage != null &&
                    controller.allMusic.isEmpty)
                  _buildLoadError()
                else if (filtered.isEmpty)
                  _buildEmptyState()
                else ...[
                  _buildSongGrid(pageItems),
                  const SizedBox(height: 16),
                  _buildPagination(filtered.length, totalPages),
                ],
                if (_selected != null) ...[
                  const SizedBox(height: 24),
                  KeyedSubtree(
                    key: _detailPanelKey,
                    child: _buildDetailPanel(_selected!, controller),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ---- Page header ----

  Widget _buildPageHeader() {
    final isMobile = ResponsiveUtils.isMobile(context);
    final title = Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: MusicLibraryColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.library_music,
            color: MusicLibraryColors.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('musicLibraryTitle'),
                style: mlText(size: 24, weight: FontWeight.w700),
              ),
              Text(
                context.tr('musicLibrarySubtitle'),
                style: mlText(
                  size: 13,
                  color: MusicLibraryColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final searchWebButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: MusicLibraryColors.primary,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: MusicLibraryColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: _openWebSearch,
      icon: const Icon(Icons.travel_explore, size: 18),
      label: Text(context.tr('musicSearchWeb')),
    );
    final addButton = ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: MusicLibraryColors.primary,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: _openAddSong,
      icon: const Icon(Icons.add, size: 18),
      label: Text(context.tr('musicAddNewSong')),
    );

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 16),
          Row(
            children: [
              if (musicWebSearchEnabled) ...[
                Expanded(child: searchWebButton),
                const SizedBox(width: 12),
              ],
              Expanded(child: addButton),
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: title),
        if (musicWebSearchEnabled) ...[
          searchWebButton,
          const SizedBox(width: 12),
        ],
        addButton,
      ],
    );
  }

  Future<void> _openAddSong() async {
    await openMusicForm(context);
  }

  Future<void> _openWebSearch() async {
    await openMusicWebSearch(context);
    if (mounted) {
      await Provider.of<MusicController>(
        context,
        listen: false,
      ).loadPublicMusic();
    }
  }

  // ---- Stats ----

  Widget _buildStatsRow(List<MusicModel> all) {
    final stats = [
      (
        Icons.music_note,
        context.tr('musicTotalSongs'),
        all.length.toString(),
        MusicLibraryColors.primary,
      ),
      (
        Icons.picture_as_pdf,
        context.tr('musicWithPdf'),
        all.where((m) => m.hasSheetMusic).length.toString(),
        MusicLibraryColors.success,
      ),
      (
        Icons.piano,
        context.tr('musicWithMidi'),
        all.where((m) => m.hasMidi).length.toString(),
        MusicLibraryColors.midiAccent,
      ),
      (
        Icons.star,
        context.tr('musicFavorites'),
        all.where((m) => m.isFavorite).length.toString(),
        MusicLibraryColors.warning,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ResponsiveUtils.isMobile(context) ? 2 : 4;
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: stats.map((s) {
            return SizedBox(
              width: width,
              height: 108,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: s.$4.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: s.$4.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: s.$4.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(s.$1, size: 16, color: s.$4),
                    ),
                    Text(
                      s.$2,
                      style: mlText(
                        size: 12,
                        color: MusicLibraryColors.textSecondary,
                      ),
                    ),
                    Text(
                      s.$3,
                      style: mlText(size: 20, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // ---- Search + filter row ----

  Widget _buildFilterPanel(List<String> keys) {
    final controls = <Widget>[
      SizedBox(
        width: 260,
        child: _boxedField(
          child: TextField(
            controller: _searchController,
            style: mlText(size: 13),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              hintText: context.tr('musicSearchHint'),
              hintStyle: mlText(
                size: 13,
                color: MusicLibraryColors.textSecondary,
              ),
              prefixIcon: const Icon(
                Icons.search,
                size: 18,
                color: MusicLibraryColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
      _dropdown<MusicCategory?>(
        hint: context.tr('musicCategory'),
        value: _category,
        items: [
          DropdownMenuItem(
            value: null,
            child: Text(context.tr('musicAllCategories')),
          ),
          ...MusicCategory.values.map(
            (c) => DropdownMenuItem(value: c, child: Text(_categoryLabel(c))),
          ),
        ],
        onChanged: (v) => setState(() {
          _category = v;
          _page = 0;
        }),
      ),
      _dropdown<String?>(
        hint: context.tr('musicLanguage'),
        value: _language,
        items: [
          DropdownMenuItem(
            value: null,
            child: Text(context.tr('musicAllLanguages')),
          ),
          ...Provider.of<MusicController>(context, listen: false)
              .availableLanguages
              .map((l) => DropdownMenuItem(value: l, child: Text(l))),
        ],
        onChanged: (v) => setState(() {
          _language = v;
          _page = 0;
        }),
      ),
      _dropdown<String?>(
        hint: context.tr('musicKey'),
        value: _musicalKey,
        items: [
          DropdownMenuItem(value: null, child: Text(context.tr('musicAnyKey'))),
          ...keys.map((k) => DropdownMenuItem(value: k, child: Text(k))),
        ],
        onChanged: (v) => setState(() {
          _musicalKey = v;
          _page = 0;
        }),
      ),
      _dropdown<String>(
        hint: context.tr('musicSortBy'),
        value: _sortBy,
        items: [
          DropdownMenuItem(
            value: 'Title A-Z',
            child: Text(context.tr('musicSortTitleAZ')),
          ),
          DropdownMenuItem(
            value: 'Newest',
            child: Text(context.tr('musicSortNewest')),
          ),
          DropdownMenuItem(
            value: 'Composer',
            child: Text(context.tr('musicComposer')),
          ),
        ],
        onChanged: (v) => setState(() => _sortBy = v ?? 'Title A-Z'),
      ),
    ];

    return Wrap(spacing: 12, runSpacing: 12, children: controls);
  }

  Widget _boxedField({required Widget child}) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  Widget _dropdown<T>({
    required String hint,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return SizedBox(
      width: 150,
      child: _boxedField(
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            isExpanded: true,
            isDense: true,
            value: value,
            hint: Text(
              hint,
              style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
            ),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
            style: mlText(size: 13),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }

  String _categoryLabel(MusicCategory c) {
    final name = c.toString().split('.').last;
    return name[0].toUpperCase() + name.substring(1);
  }

  // ---- Filter tabs ----

  Widget _buildFilterTabs() {
    final tabs = [
      (_LibraryTab.all, Icons.grid_view_rounded, context.tr('musicAllSongs')),
      (
        _LibraryTab.favorites,
        Icons.star_border_rounded,
        context.tr('musicFavorites'),
      ),
      (
        _LibraryTab.recentlyAdded,
        Icons.fiber_new_rounded,
        context.tr('musicRecentlyAdded'),
      ),
      (
        _LibraryTab.recentlyOpened,
        Icons.history_rounded,
        context.tr('musicRecentlyOpened'),
      ),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: tabs.map((t) {
        final isActive = _tab == t.$1;
        return Material(
          color: isActive
              ? MusicLibraryColors.primary
              : MusicLibraryColors.card,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() {
              _tab = t.$1;
              _page = 0;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: isActive
                    ? null
                    : Border.all(color: MusicLibraryColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    t.$2,
                    size: 15,
                    color: isActive
                        ? Colors.white
                        : MusicLibraryColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    t.$3,
                    style: mlText(
                      size: 13,
                      weight: FontWeight.w600,
                      color: isActive
                          ? Colors.white
                          : MusicLibraryColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  /// The library could not be loaded: say so, with a way to try again, rather
  /// than showing an empty or made-up list.
  Widget _buildLoadError() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off,
            size: 48,
            color: MusicLibraryColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('musicLoadFailed'),
            textAlign: TextAlign.center,
            style: mlText(size: 15, weight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(context.tr('retry')),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.music_off,
            size: 48,
            color: MusicLibraryColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('musicNoResultsFound'),
            style: mlText(size: 15, weight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // ---- Song grid ----

  Widget _buildSongGrid(List<MusicModel> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ResponsiveUtils.isMobile(context)
            ? 1
            : ResponsiveUtils.isTablet(context)
            ? 2
            : 3;
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: items
              .map((m) => SizedBox(width: width, child: _buildSongCard(m)))
              .toList(),
        );
      },
    );
  }

  Widget _buildSongCard(MusicModel music) {
    final metaParts = [
      if (music.musicalKey?.isNotEmpty == true)
        '${context.tr('musicKey')}: ${music.musicalKey}',
      if (music.duration > 0) music.formattedDuration,
      if (music.language.isNotEmpty) music.language,
    ];
    final isSelected = _selected?.id == music.id;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSelected
              ? MusicLibraryColors.primary
              : MusicLibraryColors.border,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: MusicLibraryColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.music_note,
                  color: MusicLibraryColors.primary,
                  size: 26,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () => _toggleFavorite(music),
                child: Icon(
                  music.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: music.isFavorite
                      ? MusicLibraryColors.warning
                      : MusicLibraryColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            music.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mlText(size: 15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            '${context.tr('musicComposer')}: ${music.composer.isNotEmpty ? music.composer : context.tr('musicUnknown')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
          ),
          const SizedBox(height: 8),
          _categoryBadge(music.displayCategory),
          const SizedBox(height: 8),
          Row(
            children: [
              if (music.hasSheetMusic)
                _fileBadge(
                  Icons.picture_as_pdf,
                  'PDF',
                  MusicLibraryColors.success,
                ),
              if (music.hasSheetMusic && music.hasMidi)
                const SizedBox(width: 8),
              if (music.hasMidi)
                _fileBadge(Icons.piano, 'MIDI', MusicLibraryColors.midiAccent),
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              metaParts.join(' | '),
              style: mlText(size: 11, color: MusicLibraryColors.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                side: BorderSide(
                  color: isSelected
                      ? MusicLibraryColors.primary
                      : MusicLibraryColors.border,
                ),
                backgroundColor: isSelected
                    ? MusicLibraryColors.primary.withValues(alpha: 0.06)
                    : null,
              ),
              onPressed: () => _selectMusic(music),
              icon: isSelected
                  ? const Icon(Icons.check_circle, size: 16)
                  : null,
              label: Text(
                isSelected
                    ? context.tr('musicViewingDetails')
                    : context.tr('musicViewDetails'),
                style: mlText(
                  size: 13,
                  weight: FontWeight.w600,
                  color: MusicLibraryColors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: MusicLibraryColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: mlText(
          size: 11,
          weight: FontWeight.w600,
          color: MusicLibraryColors.primary,
        ),
      ),
    );
  }

  Widget _fileBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: mlText(size: 11, weight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleFavorite(MusicModel music) async {
    final controller = Provider.of<MusicController>(context, listen: false);
    final success = await controller.toggleFavorite(music);
    if (!success && mounted) {
      Get.snackbar(
        context.tr('musicCouldNotUpdateFavorite'),
        context.tr('musicTryAgainMoment'),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    }
  }

  // ---- Pagination ----

  Widget _buildPagination(int total, int totalPages) {
    final start = _page * _pageSize + 1;
    final end = (start + _pageSize - 1).clamp(0, total);
    final isMobile = ResponsiveUtils.isMobile(context);

    final label = Text(
      '${context.tr('musicShowing')} $start–$end ${context.tr('musicOf')} $total ${context.tr('musicSongsWord')}',
      style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
    );

    final pager = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _pageArrow(
          Icons.chevron_left,
          _page > 0,
          () => setState(() => _page--),
        ),
        for (var i = 0; i < totalPages && i < 7; i++) _pageNumber(i),
        _pageArrow(
          Icons.chevron_right,
          _page < totalPages - 1,
          () => setState(() => _page++),
        ),
      ],
    );

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label, const SizedBox(height: 8), pager],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [label, pager],
    );
  }

  Widget _pageArrow(IconData icon, bool enabled, VoidCallback onTap) {
    return IconButton(
      icon: Icon(icon, size: 18),
      color: enabled
          ? MusicLibraryColors.textPrimary
          : MusicLibraryColors.border,
      onPressed: enabled ? onTap : null,
    );
  }

  Widget _pageNumber(int index) {
    final isActive = index == _page;
    return InkWell(
      onTap: () => setState(() => _page = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? MusicLibraryColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '${index + 1}',
          style: mlText(
            size: 13,
            weight: FontWeight.w600,
            color: isActive ? Colors.white : MusicLibraryColors.textPrimary,
          ),
        ),
      ),
    );
  }

  // ---- Detail panel ----

  Widget _buildDetailPanel(MusicModel music, MusicController controller) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDetailHeader(music, controller),
          const SizedBox(height: 16),
          _buildDetailMetaRow(music),
          const SizedBox(height: 16),
          _buildDetailTabs(),
          const SizedBox(height: 16),
          _buildDetailTabContent(music),
        ],
      ),
    );
  }

  Widget _buildDetailHeader(MusicModel music, MusicController controller) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: MusicLibraryColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.music_note,
            color: MusicLibraryColors.primary,
            size: 26,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                music.title,
                style: mlText(size: 18, weight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              _categoryBadge(music.displayCategory),
            ],
          ),
        ),
        IconButton(
          tooltip: music.isFavorite
              ? context.tr('musicRemoveFavorite')
              : context.tr('musicAddToFavorites'),
          icon: Icon(
            music.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
            color: music.isFavorite
                ? MusicLibraryColors.warning
                : MusicLibraryColors.textSecondary,
          ),
          onPressed: () => _toggleFavorite(music),
        ),
        if (_canEdit(context, music))
          IconButton(
            tooltip: context.tr('edit'),
            icon: const Icon(
              Icons.edit_outlined,
              color: MusicLibraryColors.textSecondary,
            ),
            onPressed: () => openMusicForm(context, music: music),
          ),
        if (_isSuperAdmin(context))
          IconButton(
            tooltip: context.tr('delete'),
            icon: const Icon(
              Icons.delete_outline,
              color: MusicLibraryColors.danger,
            ),
            onPressed: () => _confirmDelete(music, controller),
          )
        else if (_canEdit(context, music))
          // The one who added the song can fix it but not remove it.
          IconButton(
            tooltip: context.tr('musicContactAdminToDelete'),
            icon: const Icon(
              Icons.delete_outline,
              color: MusicLibraryColors.textSecondary,
            ),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('musicContactAdminToDelete'))),
            ),
          ),
        IconButton(
          tooltip: context.tr('close'),
          icon: const Icon(
            Icons.close,
            color: MusicLibraryColors.textSecondary,
          ),
          onPressed: () => setState(() => _selected = null),
        ),
      ],
    );
  }

  /// A super admin may edit any public song; the person who added a song may
  /// edit their own. Only a super admin may delete.
  bool _canEdit(BuildContext context, MusicModel music) {
    final auth = Provider.of<AuthController>(context, listen: false);
    return auth.isSuperAdmin ||
        (music.createdBy != null && music.createdBy == auth.currentUser?.id);
  }

  bool _isSuperAdmin(BuildContext context) {
    return Provider.of<AuthController>(context, listen: false).isSuperAdmin;
  }

  void _confirmDelete(MusicModel music, MusicController controller) {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('musicDeleteSongTitle')),
        content: Text(
          '${context.tr('musicDeleteSongConfirmPrefix')} "${music.title}"${context.tr('musicDeleteSongConfirmSuffix')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: MusicLibraryColors.danger,
            ),
            onPressed: () async {
              Get.back();
              final success = await controller.deleteMusic(music.id);
              if (success && mounted) setState(() => _selected = null);
            },
            child: Text(context.tr('delete')),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailMetaRow(MusicModel music) {
    final items = [
      (
        context.tr('musicComposer'),
        music.composer.isNotEmpty ? music.composer : context.tr('musicUnknown'),
      ),
      if (music.author?.isNotEmpty == true)
        (context.tr('musicAuthor'), music.author!),
      (
        context.tr('musicLanguage'),
        music.language.isNotEmpty ? music.language : context.tr('musicUnknown'),
      ),
      if (music.musicalKey?.isNotEmpty == true)
        (context.tr('musicKey'), music.musicalKey!),
      if (music.tempo != null) (context.tr('musicTempo'), '${music.tempo} BPM'),
      if (music.duration > 0)
        (context.tr('musicDuration'), music.formattedDuration),
    ];
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: items.map((i) {
        return RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: '${i.$1}: ',
                style: mlText(
                  size: 12,
                  color: MusicLibraryColors.textSecondary,
                ),
              ),
              TextSpan(
                text: i.$2,
                style: mlText(size: 12, weight: FontWeight.w600),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDetailTabs() {
    final tabs = [
      context.tr('musicOverview'),
      context.tr('musicLyrics'),
      context.tr('musicScorePdf'),
      'MIDI',
      context.tr('musicFiles'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.asMap().entries.map((e) {
          final isActive = _detailTabIndex == e.key;
          return InkWell(
            onTap: () => setState(() => _detailTabIndex = e.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isActive
                        ? MusicLibraryColors.primary
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                e.value,
                style: mlText(
                  size: 13,
                  weight: FontWeight.w600,
                  color: isActive
                      ? MusicLibraryColors.primary
                      : MusicLibraryColors.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDetailTabContent(MusicModel music) {
    switch (_detailTabIndex) {
      case 1:
        return _lyricsCard(music, expanded: true);
      case 2:
        return _pdfCard(music, expanded: true);
      case 3:
        return _midiCard(music, expanded: true);
      case 4:
        return _filesCard(music);
      default:
        return _buildOverview(music);
    }
  }

  Widget _buildOverview(MusicModel music) {
    if (ResponsiveUtils.isMobile(context)) {
      return Column(
        children: [
          _songInfoCard(music),
          const SizedBox(height: 16),
          _lyricsCard(music, expanded: false),
          const SizedBox(height: 16),
          _pdfCard(music, expanded: false),
          const SizedBox(height: 12),
          _midiCard(music, expanded: false),
          const SizedBox(height: 12),
          _filesCard(music),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _songInfoCard(music)),
        const SizedBox(width: 16),
        Expanded(child: _lyricsCard(music, expanded: false)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            children: [
              _pdfCard(music, expanded: false),
              const SizedBox(height: 12),
              _midiCard(music, expanded: false),
              const SizedBox(height: 12),
              _filesCard(music),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cardShell(String title, Widget child) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MusicLibraryColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: mlText(size: 14, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _songInfoCard(MusicModel music) {
    final rows = [
      (context.tr('musicTitle'), music.title),
      (
        context.tr('musicComposer'),
        music.composer.isNotEmpty ? music.composer : context.tr('musicUnknown'),
      ),
      (
        context.tr('musicAuthor'),
        music.author?.isNotEmpty == true
            ? music.author!
            : context.tr('musicUnknown'),
      ),
      (
        context.tr('musicLanguage'),
        music.language.isNotEmpty ? music.language : context.tr('musicUnknown'),
      ),
      (context.tr('musicCategory'), music.displayCategory),
      if (music.musicalKey?.isNotEmpty == true)
        (context.tr('musicKey'), music.musicalKey!),
      if (music.tempo != null) (context.tr('musicTempo'), '${music.tempo} BPM'),
      if (music.duration > 0)
        (context.tr('musicDuration'), music.formattedDuration),
      if (music.season?.isNotEmpty == true)
        (context.tr('musicSeason'), music.season!),
      if (music.voicePart?.isNotEmpty == true)
        (context.tr('musicVoicePart'), music.voicePart!),
    ];
    return _cardShell(
      context.tr('musicSongInformation'),
      Column(
        children: rows.map((r) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 90,
                  child: Text(
                    r.$1,
                    style: mlText(
                      size: 12,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    r.$2,
                    style: mlText(size: 12, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _lyricsCard(MusicModel music, {required bool expanded}) {
    return _cardShell(
      context.tr('musicLyrics'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            music.lyrics.isNotEmpty
                ? music.lyrics
                : context.tr('musicNoLyricsAvailable'),
            maxLines: expanded ? null : 8,
            overflow: expanded ? null : TextOverflow.fade,
            style: mlText(size: expanded ? 15 : 13, height: 1.6),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: MusicLibraryColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: music.lyrics.isNotEmpty
                ? () => _copyLyrics(music.lyrics)
                : null,
            icon: const Icon(Icons.copy, size: 14),
            label: Text(
              context.tr('musicCopyLyrics'),
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  void _copyLyrics(String text) {
    Clipboard.setData(ClipboardData(text: text));
    Get.snackbar(
      context.tr('musicCopied'),
      context.tr('musicLyricsCopiedToClipboard'),
      backgroundColor: MusicLibraryColors.success,
      colorText: Colors.white,
    );
  }

  Widget _pdfCard(MusicModel music, {required bool expanded}) {
    return _cardShell(
      context.tr('musicScorePdf'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (music.hasSheetMusic) ...[
            if (expanded)
              SizedBox(height: 420, child: PdfDocumentViewer(music: music)),
            const SizedBox(height: 8),
            Text(
              '${music.title} - Score.pdf',
              style: mlText(size: 12, weight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _smallButton(
                  context.tr('musicOpen'),
                  Icons.open_in_new,
                  () => _openUrl(music.sheetMusicUrl!),
                ),
                _smallButton(
                  context.tr('download'),
                  Icons.download,
                  () =>
                      _downloadFile(music.sheetMusicUrl!, '${music.title}.pdf'),
                ),
              ],
            ),
          ] else
            Text(
              context.tr('musicNoPdfUploaded'),
              style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
            ),
        ],
      ),
    );
  }

  Widget _midiCard(MusicModel music, {required bool expanded}) {
    return _cardShell(
      'MIDI',
      music.hasMidi
          ? Row(
              children: [
                const Icon(
                  Icons.piano,
                  size: 18,
                  color: MusicLibraryColors.midiAccent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${music.title} - MIDI.mid',
                    style: mlText(size: 12, weight: FontWeight.w600),
                  ),
                ),
                _smallButton(
                  context.tr('musicOpen'),
                  Icons.play_arrow,
                  () => _openUrl(music.midiUrl!),
                ),
                const SizedBox(width: 8),
                _smallButton(
                  context.tr('download'),
                  Icons.download,
                  () => _downloadFile(music.midiUrl!, '${music.title}.mid'),
                ),
              ],
            )
          : Text(
              context.tr('musicNoMidiFile'),
              style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
            ),
    );
  }

  Widget _filesCard(MusicModel music) {
    final rows =
        <(IconData, String, String, VoidCallback, String, VoidCallback)>[
          if (music.hasSheetMusic)
            (
              Icons.picture_as_pdf,
              '${music.title} - Score.pdf',
              'PDF',
              () => _openUrl(music.sheetMusicUrl!),
              context.tr('download'),
              () => _downloadFile(music.sheetMusicUrl!, '${music.title}.pdf'),
            ),
          if (music.hasMidi)
            (
              Icons.piano,
              '${music.title} - MIDI.mid',
              'MIDI',
              () => _openUrl(music.midiUrl!),
              context.tr('download'),
              () => _downloadFile(music.midiUrl!, '${music.title}.mid'),
            ),
        ];

    if (rows.isEmpty) {
      return _cardShell(
        context.tr('musicFiles'),
        Text(
          context.tr('musicNoFilesAttached'),
          style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
        ),
      );
    }

    return _cardShell(
      context.tr('musicFiles'),
      Column(
        children: rows.map((r) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(r.$1, size: 16, color: MusicLibraryColors.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r.$2,
                    style: mlText(size: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  r.$3,
                  style: mlText(
                    size: 11,
                    color: MusicLibraryColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                _smallButton(context.tr('musicOpen'), Icons.open_in_new, r.$4),
                const SizedBox(width: 4),
                _smallButton(r.$5, Icons.download, r.$6),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _smallButton(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: const BorderSide(color: MusicLibraryColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 13),
      label: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }

  Future<void> _openUrl(String url) async {
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      Get.snackbar(
        context.tr('musicCouldNotOpenFile'),
        context.tr('musicTryAgainMoment'),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    }
  }

  /// These URLs are always this app's own Supabase storage (library songs
  /// only ever get PDF/MIDI files saved locally -- see
  /// `MusicService.saveWebMusicResult`), so a direct fetch works: unlike
  /// swahilimusicnotes.com, Supabase Storage's public bucket sends CORS
  /// headers. No need to route through `fetch-music-file`, which is
  /// deliberately locked to that one external host anyway.
  Future<void> _downloadFile(String url, String fileName) async {
    Uint8List? bytes;
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) bytes = response.bodyBytes;
    } catch (_) {
      bytes = null;
    }
    if (!mounted) return;

    if (bytes == null) {
      Get.snackbar(
        context.tr('musicDownloadFailed'),
        context.tr('musicTryAgainMoment'),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
      return;
    }

    final extension = fileName.split('.').last;
    await FilePicker.platform.saveFile(
      dialogTitle: '${context.tr('save')} $fileName',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [extension],
      bytes: bytes,
    );

    if (mounted) {
      Get.snackbar(
        context.tr('musicDownloaded'),
        '$fileName ${context.tr('musicFileDownloadedSuffix')}',
        backgroundColor: MusicLibraryColors.success,
        colorText: Colors.white,
      );
    }
  }
}
