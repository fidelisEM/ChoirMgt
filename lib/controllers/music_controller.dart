import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import '../models/music_model.dart';
import '../models/web_music_search_result.dart';
import '../services/music_service.dart';
import '../utils/logger.dart';
import '../utils/web_music_bulk.dart';

class MusicController extends ChangeNotifier {
  final MusicService _musicService = MusicService();

  // State variables
  List<MusicModel> _allMusic = [];
  List<MusicModel> _filteredMusic = [];
  List<MusicModel> _featuredMusic = [];
  List<MusicModel> _popularMusic = [];

  /// The songs the signed-in person has starred; each person has their own.
  Set<String> _favoriteIds = {};

  bool _isLoading = false;
  bool _isSearching = false;
  String _searchQuery = '';
  MusicCategory? _selectedCategory;
  String? _selectedLanguage;
  String? _errorMessage;

  List<WebMusicSearchResult> _webSearchResults = [];
  bool _isWebSearching = false;
  String? _webSearchError;

  // Getters
  List<MusicModel> get allMusic => _allMusic;
  List<MusicModel> get filteredMusic => _filteredMusic;
  List<MusicModel> get featuredMusic => _featuredMusic;
  List<MusicModel> get popularMusic => _popularMusic;
  bool get isLoading => _isLoading;
  bool get isSearching => _isSearching;
  String get searchQuery => _searchQuery;
  MusicCategory? get selectedCategory => _selectedCategory;
  String? get selectedLanguage => _selectedLanguage;
  String? get errorMessage => _errorMessage;

  List<WebMusicSearchResult> get webSearchResults => _webSearchResults;
  bool get isWebSearching => _isWebSearching;
  String? get webSearchError => _webSearchError;

  bool get hasMusic => _allMusic.isNotEmpty;
  bool get hasFilteredMusic => _filteredMusic.isNotEmpty;

  // Available categories and languages
  List<MusicCategory> get availableCategories => MusicCategory.values;
  List<String> get availableLanguages => _getAvailableLanguages();

  // Load all public music
  Future<void> loadPublicMusic() async {
    await _performAsyncOperation(() async {
      final music = await _musicService.getPublicMusic();
      _favoriteIds = await _musicService.getFavoriteIds();
      _allMusic = _withFavorites(music);
      _filteredMusic = List.from(_allMusic);
      Logger.info('Loaded ${_allMusic.length} public music tracks');
    });
  }

  // Load choir-specific music
  Future<void> loadChoirMusic(String choirId) async {
    await _performAsyncOperation(() async {
      final music = await _musicService.getChoirMusic(choirId);
      _favoriteIds = await _musicService.getFavoriteIds();
      _allMusic = _withFavorites(music);
      _filteredMusic = List.from(_allMusic);
      Logger.info('Loaded ${_allMusic.length} music tracks for choir $choirId');
    });
  }

  // Load featured music
  Future<void> loadFeaturedMusic() async {
    try {
      _featuredMusic = await _musicService.getFeaturedMusic();
      notifyListeners();
      Logger.info('Loaded ${_featuredMusic.length} featured music tracks');
    } catch (e) {
      Logger.error('Error loading featured music: $e');
      _errorMessage = 'Failed to load featured music';
      notifyListeners();
    }
  }

  // Load popular music
  Future<void> loadPopularMusic() async {
    try {
      _popularMusic = await _musicService.getPopularMusic();
      notifyListeners();
      Logger.info('Loaded ${_popularMusic.length} popular music tracks');
    } catch (e) {
      Logger.error('Error loading popular music: $e');
      _errorMessage = 'Failed to load popular music';
      notifyListeners();
    }
  }

  // Search music
  Future<void> searchMusic(String query) async {
    _searchQuery = query;
    _isSearching = true;
    notifyListeners();

    try {
      if (query.isEmpty) {
        _filteredMusic = List.from(_allMusic);
      } else {
        _filteredMusic = await _musicService.searchMusic(query);
      }
      _errorMessage = null;
    } catch (e) {
      Logger.error('Error searching music: $e');
      _errorMessage = 'Search failed. Please try again.';
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  // Filter by category
  Future<void> filterByCategory(MusicCategory? category) async {
    _selectedCategory = category;
    await _performAsyncOperation(() async {
      if (category == null) {
        _filteredMusic = List.from(_allMusic);
      } else {
        _filteredMusic = await _musicService.getMusicByCategory(category);
      }
      Logger.info('Filtered by category: ${category?.toString() ?? 'All'}');
    });
  }

  // Filter by language
  Future<void> filterByLanguage(String? language) async {
    _selectedLanguage = language;
    await _performAsyncOperation(() async {
      if (language == null || language.isEmpty) {
        _filteredMusic = List.from(_allMusic);
      } else {
        _filteredMusic = await _musicService.getMusicByLanguage(language);
      }
      Logger.info('Filtered by language: ${language ?? 'All'}');
    });
  }

  // Clear all filters
  void clearFilters() {
    _selectedCategory = null;
    _selectedLanguage = null;
    _searchQuery = '';
    _filteredMusic = List.from(_allMusic);
    _errorMessage = null;
    notifyListeners();
    Logger.info('All filters cleared');
  }

  // Get music by ID
  Future<MusicModel?> getMusicById(String musicId) async {
    try {
      return await _musicService.getMusicById(musicId);
    } catch (e) {
      Logger.error('Error getting music by ID: $e');
      return null;
    }
  }

  // Add new music
  Future<bool> addMusic(MusicModel music) async {
    try {
      final success = await _musicService.addMusic(music);
      if (success) {
        await loadPublicMusic(); // Refresh the list
        Logger.info('Music added successfully: ${music.title}');
      }
      return success;
    } catch (e) {
      Logger.error('Error adding music: $e');
      _errorMessage = 'Failed to add music';
      notifyListeners();
      return false;
    }
  }

  // Update music
  Future<bool> updateMusic(MusicModel music) async {
    try {
      final success = await _musicService.updateMusic(music);
      if (success) {
        await loadPublicMusic(); // Refresh the list
        Logger.info('Music updated successfully: ${music.title}');
      }
      return success;
    } catch (e) {
      Logger.error('Error updating music: $e');
      _errorMessage = 'Failed to update music';
      notifyListeners();
      return false;
    }
  }

  // Toggle a song's favorite flag, updating local state optimistically.
  Future<bool> toggleFavorite(MusicModel music) async {
    final newValue = !music.isFavorite;
    final success = await _musicService.setFavorite(music.id, newValue);
    if (success) {
      if (newValue) {
        _favoriteIds.add(music.id);
      } else {
        _favoriteIds.remove(music.id);
      }
      _replaceInLists(music.copyWith(isFavorite: newValue));
      notifyListeners();
    }
    return success;
  }

  /// Marks the songs this person has starred. The old shared flag on the song
  /// itself is ignored.
  List<MusicModel> _withFavorites(List<MusicModel> music) => [
    for (final m in music) m.copyWith(isFavorite: _favoriteIds.contains(m.id)),
  ];

  void _replaceInLists(MusicModel updated) {
    _allMusic = _allMusic.map((m) => m.id == updated.id ? updated : m).toList();
    _filteredMusic = _filteredMusic
        .map((m) => m.id == updated.id ? updated : m)
        .toList();
  }

  // Delete music
  Future<bool> deleteMusic(String musicId) async {
    try {
      final success = await _musicService.deleteMusic(musicId);
      if (success) {
        await loadPublicMusic(); // Refresh the list
        Logger.info('Music deleted successfully: $musicId');
      }
      return success;
    } catch (e) {
      Logger.error('Error deleting music: $e');
      _errorMessage = 'Failed to delete music';
      notifyListeners();
      return false;
    }
  }

  // Search swahilimusicnotes.com on demand (not the local library search).
  Future<void> searchWeb(String query) async {
    _isWebSearching = true;
    _webSearchError = null;
    notifyListeners();

    try {
      _webSearchResults = await _musicService.searchSwahiliMusicWeb(query);
      if (_webSearchResults.isEmpty) {
        _webSearchError = 'No results found for "$query"';
      }
    } catch (e) {
      _webSearchError =
          'Web search is not available right now. Please try again later.';
      Logger.error('Web search failed: $e');
    } finally {
      _isWebSearching = false;
      notifyListeners();
    }
  }

  void clearWebSearch() {
    _webSearchResults = [];
    _webSearchError = null;
    notifyListeners();
  }

  /// Download a web search result's PDF/MIDI and save it into this app's
  /// own storage and database, so future searches hit local data first.
  Future<MusicModel?> saveWebSearchResult(WebMusicSearchResult result) async {
    try {
      final saved = await _musicService.saveWebMusicResult(result);
      if (saved != null) {
        await loadPublicMusic();
        Logger.info('Saved web music result: ${result.title}');
      }
      return saved;
    } catch (e) {
      Logger.error('Error saving web search result: $e');
      return null;
    }
  }

  /// Saves many search results into the library, one after another. A song
  /// already in the library is left as it is and counted as such.
  Future<BulkSaveSummary> saveWebSearchResultsBulk(
    List<WebMusicSearchResult> items, {
    void Function(int done, int total)? onProgress,
    bool Function()? cancelled,
  }) async {
    final summary = await saveManyWebSongs(
      items,
      (r) async {
        final existing = await _musicService.findDuplicate(
          r.title,
          r.composer ?? 'Unknown',
        );
        if (existing != null) return BulkOutcome.alreadyThere;
        final saved = await _musicService.saveWebMusicResult(r);
        return saved == null ? BulkOutcome.failed : BulkOutcome.saved;
      },
      onProgress: onProgress,
      cancelled: cancelled,
    );
    if (summary.saved.isNotEmpty) await loadPublicMusic();
    return summary;
  }

  /// The PDFs (and MIDI files) of [items] gathered into one zip to download,
  /// or null when none could be fetched. Files that cannot be fetched are
  /// left out and named in [failed]; those not reached because it was stopped
  /// are named in [notTried].
  Future<Uint8List?> zipWebSearchResults(
    List<WebMusicSearchResult> items, {
    List<String>? failed,
    List<String>? notTried,
    void Function(int done, int total)? onProgress,
    bool Function()? cancelled,
  }) async {
    final files = <SongFiles>[];
    var done = 0;
    onProgress?.call(0, items.length);
    for (final r in items) {
      if (cancelled?.call() ?? false) {
        notTried?.addAll(items.skip(done).map((i) => i.title));
        break;
      }
      final pdf = r.hasPdf
          ? await _musicService.downloadFileBytes(r.pdfUrl!)
          : null;
      final midi = r.hasMidi
          ? await _musicService.downloadFileBytes(r.midiUrl!)
          : null;
      if (pdf == null && midi == null) {
        failed?.add(r.title);
      } else {
        files.add(SongFiles(title: r.title, pdf: pdf, midi: midi));
      }
      onProgress?.call(++done, items.length);
    }
    return zipSongFiles(files);
  }

  // Refresh all data
  Future<void> refreshData() async {
    await _performAsyncOperation(() async {
      await loadPublicMusic();
      await loadFeaturedMusic();
      await loadPopularMusic();
      Logger.info('All music data refreshed');
    });
  }

  // Initialize sample data
  Future<void> initializeSampleData() async {
    await _performAsyncOperation(() async {
      await _musicService.initializeSampleData();
      await loadPublicMusic();
      Logger.info('Sample music data initialized');
    });
  }

  // Clear error message
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  // Private helper methods
  Future<void> _performAsyncOperation(Future<void> Function() operation) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await operation();
    } catch (e) {
      Logger.error('Async operation failed: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  List<String> _getAvailableLanguages() {
    final languages = <String>{};
    for (final music in _allMusic) {
      if (music.language.isNotEmpty) {
        languages.add(music.language);
      }
    }
    return languages.toList()..sort();
  }

  // Get music by difficulty
  List<MusicModel> getMusicByDifficulty(MusicDifficulty difficulty) {
    return _allMusic.where((music) => music.difficulty == difficulty).toList();
  }

  // Get music with audio
  List<MusicModel> getMusicWithAudio() {
    return _allMusic.where((music) => music.hasAudio).toList();
  }

  // Get music with sheet music
  List<MusicModel> getMusicWithSheetMusic() {
    return _allMusic.where((music) => music.hasSheetMusic).toList();
  }

  // Get recently added music
  List<MusicModel> getRecentMusic([int limit = 10]) {
    final sortedMusic = List<MusicModel>.from(_allMusic);
    sortedMusic.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sortedMusic.take(limit).toList();
  }

  // Statistics
  int get totalMusicCount => _allMusic.length;
  int get swahiliMusicCount =>
      _allMusic.where((m) => m.category == MusicCategory.swahili).length;
  int get englishMusicCount =>
      _allMusic.where((m) => m.category == MusicCategory.english).length;
  int get hymnCount =>
      _allMusic.where((m) => m.category == MusicCategory.hymn).length;

  @override
  void dispose() {
    _musicService.clearCache();
    super.dispose();
  }
}
