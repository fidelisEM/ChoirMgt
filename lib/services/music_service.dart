import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/paged_query.dart';
import '../models/music_model.dart';
import '../models/web_music_search_result.dart';
import '../utils/logger.dart';

class MusicService {
  factory MusicService() => _instance;
  MusicService._internal();
  static final MusicService _instance = MusicService._internal();

  final _supabase = Supabase.instance.client;
  static const _sheetMusicBucket = 'sheet-music';

  // Get all public music
  /// The shared library. A failure is passed on, not hidden: the screen says
  /// the library could not be loaded rather than showing made-up songs.
  Future<List<MusicModel>> getPublicMusic() async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('music')
            .select()
            .eq('is_public', true)
            .order('created_at', ascending: false)
            .order('id')
            .range(from, to),
      );
      return rows.map(MusicModel.fromJson).toList();
    } catch (e) {
      Logger.error('Error fetching public music: $e');
      rethrow;
    }
  }

  // Get music by choir ID
  Future<List<MusicModel>> getChoirMusic(String choirId) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('music')
            .select()
            .or('choir_id.eq.$choirId,is_public.eq.true')
            .order('created_at', ascending: false)
            .order('id')
            .range(from, to),
      );
      return rows.map(MusicModel.fromJson).toList();
    } catch (e) {
      Logger.error('Error fetching choir music: $e');
      rethrow;
    }
  }

  // Get music by category
  Future<List<MusicModel>> getMusicByCategory(MusicCategory category) async {
    try {
      final response = await _supabase
          .from('music')
          .select()
          .eq('category', category.toString().split('.').last)
          .eq('is_public', true)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => MusicModel.fromJson(json))
          .toList();
    } catch (e) {
      Logger.error('Error fetching music by category: $e');
      return _filterSampleMusicByCategory(category);
    }
  }

  // Search music by title, artist, or lyrics
  Future<List<MusicModel>> searchMusic(String query) async {
    try {
      if (query.isEmpty) return await getPublicMusic();

      final response = await _supabase
          .from('music')
          .select()
          .or(
            'title.ilike.%$query%,artist.ilike.%$query%,lyrics.ilike.%$query%',
          )
          .eq('is_public', true)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => MusicModel.fromJson(json))
          .toList();
    } catch (e) {
      Logger.error('Error searching music: $e');
      return _searchSampleMusic(query);
    }
  }

  // Get music by language
  Future<List<MusicModel>> getMusicByLanguage(String language) async {
    try {
      final response = await _supabase
          .from('music')
          .select()
          .eq('language', language)
          .eq('is_public', true)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => MusicModel.fromJson(json))
          .toList();
    } catch (e) {
      Logger.error('Error fetching music by language: $e');
      return _filterSampleMusicByLanguage(language);
    }
  }

  /// A song already in the library with the same title and composer (ignoring
  /// case), other than [excludeId]; null when there is none.
  Future<MusicModel?> findDuplicate(
    String title,
    String composer, {
    String? excludeId,
  }) async {
    try {
      final escaped = title
          .trim()
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final rows = await _supabase
          .from('music')
          .select()
          .ilike('title', escaped);
      final wanted = composer.trim().toLowerCase();
      for (final row in rows) {
        final m = MusicModel.fromJson(row);
        if (m.id != excludeId && m.composer.trim().toLowerCase() == wanted) {
          return m;
        }
      }
    } catch (e) {
      Logger.error('Error checking for a duplicate song: $e');
    }
    return null;
  }

  // Add new music
  Future<bool> addMusic(MusicModel music) async {
    try {
      final payload = music.toJson();
      if (music.id.isEmpty) payload.remove('id');
      await _supabase.from('music').insert(payload);
      Logger.info('Music added successfully: ${music.title}');
      return true;
    } catch (e) {
      Logger.error('Error adding music: $e');
      return false;
    }
  }

  // Update existing music
  Future<bool> updateMusic(MusicModel music) async {
    try {
      final updatedMusic = music.copyWith(updatedAt: DateTime.now());
      final payload = updatedMusic.toJson()..remove('id');
      await _supabase.from('music').update(payload).eq('id', music.id);
      Logger.info('Music updated successfully: ${music.title}');
      return true;
    } catch (e) {
      Logger.error('Error updating music: $e');
      return false;
    }
  }

  /// The songs the signed-in person has starred (migration 073).
  Future<Set<String>> getFavoriteIds() async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('music_favorites')
            .select('music_id')
            .order('music_id')
            .range(from, to),
      );
      return {for (final r in rows) '${r['music_id']}'};
    } catch (e) {
      Logger.error('Error fetching favourites: $e');
      return {};
    }
  }

  /// Stars or un-stars a song for the signed-in person only.
  Future<bool> setFavorite(String musicId, bool isFavorite) async {
    try {
      if (isFavorite) {
        await _supabase
            .from('music_favorites')
            .upsert(
              {'music_id': musicId},
              onConflict: 'user_id,music_id',
              ignoreDuplicates: true,
            );
      } else {
        await _supabase
            .from('music_favorites')
            .delete()
            .eq('music_id', musicId);
      }
      return true;
    } catch (e) {
      Logger.error('Error updating favorite: $e');
      return false;
    }
  }

  /// Upload a PDF score and return its public library URL.
  ///
  /// The bucket policy limits writes to the signed-in user's own folder;
  /// the public read policy allows choir members to view or download scores.
  Future<String?> uploadSheetMusicPdf({
    required Uint8List bytes,
    required String fileName,
  }) async {
    return _uploadToSheetMusicBucket(
      bytes: bytes,
      fileName: fileName,
      contentType: 'application/pdf',
    );
  }

  /// Upload a MIDI file and return its public library URL.
  Future<String?> uploadMidiFile({
    required Uint8List bytes,
    required String fileName,
  }) async {
    return _uploadToSheetMusicBucket(
      bytes: bytes,
      fileName: fileName,
      contentType: 'audio/midi',
    );
  }

  /// Upload arbitrary bytes (PDF or MIDI) into the shared sheet-music
  /// bucket and return their public URL.
  ///
  /// The bucket policy limits writes to the signed-in user's own folder;
  /// the public read policy allows choir members to view or download files.
  Future<String?> _uploadToSheetMusicBucket({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      Logger.warning(
        'Cannot upload to sheet-music bucket without an authenticated user',
      );
      return null;
    }

    if (bytes.isEmpty) {
      Logger.warning('Cannot upload an empty file to the sheet-music bucket');
      return null;
    }

    final safeName = fileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final objectPath =
        '${user.id}/${DateTime.now().microsecondsSinceEpoch}_$safeName';

    try {
      await _supabase.storage
          .from(_sheetMusicBucket)
          .uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: false),
          );
      return _supabase.storage.from(_sheetMusicBucket).getPublicUrl(objectPath);
    } catch (e) {
      Logger.error('Error uploading to sheet-music bucket: $e');
      return null;
    }
  }

  /// Downloads [url] via the `fetch-music-file` Edge Function rather than
  /// fetching it directly -- swahilimusicnotes.com sends no CORS headers,
  /// so a direct browser fetch always fails with "Failed to fetch"
  /// (confirmed from the running app's console).
  Future<Uint8List?> downloadFileBytes(String url) async {
    try {
      final response = await _supabase.functions.invoke(
        'fetch-music-file',
        queryParameters: {'url': url},
      );

      if (response.data is Uint8List) {
        return response.data as Uint8List;
      }
      Logger.warning('Unexpected response fetching $url: ${response.data}');
      return null;
    } catch (e) {
      Logger.error('Error downloading $url: $e');
      return null;
    }
  }

  /// Search swahilimusicnotes.com for songs matching [query], via the
  /// `search-swahili-music` Edge Function.
  ///
  /// This goes through an Edge Function rather than calling the site
  /// directly because swahilimusicnotes.com sends no CORS headers, so a
  /// direct call from Flutter web is always rejected by the browser.
  Future<List<WebMusicSearchResult>> searchSwahiliMusicWeb(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];

    try {
      final response = await _supabase.functions.invoke(
        'search-swahili-music',
        queryParameters: {'q': trimmed},
      );

      final data = response.data;
      if (data is! Map || data['results'] is! List) return [];

      return (data['results'] as List)
          .whereType<Map>()
          .map(
            (json) =>
                WebMusicSearchResult.fromJson(Map<String, dynamic>.from(json)),
          )
          .toList();
    } catch (e) {
      // Passed on, so the screen can say the search is unavailable instead of
      // claiming there are no results.
      Logger.error('Error searching Swahili music web: $e');
      rethrow;
    }
  }

  /// Download a web search result's PDF/MIDI and save it permanently into
  /// this app's own storage and database, so future searches for the same
  /// song are served locally instead of re-fetching from the web.
  ///
  /// Deliberately leaves `id` unset -- the `music` table now generates a
  /// real UUID by default (migration 009), which is what fixes the old
  /// "invalid input syntax for type uuid" sync failures.
  Future<MusicModel?> saveWebMusicResult(WebMusicSearchResult result) async {
    try {
      // Already saved: use that one instead of adding a second copy.
      final existing = await findDuplicate(
        result.title,
        result.composer ?? 'Unknown',
      );
      if (existing != null) return existing;

      String? pdfUrl;
      if (result.hasPdf) {
        final pdfBytes = await downloadFileBytes(result.pdfUrl!);
        if (pdfBytes == null) {
          Logger.error(
            'Aborting save for "${result.title}": PDF download failed',
          );
          return null;
        }
        pdfUrl = await _uploadToSheetMusicBucket(
          bytes: pdfBytes,
          fileName: '${_safeFileNameBase(result.title)}.pdf',
          contentType: 'application/pdf',
        );
        if (pdfUrl == null) {
          Logger.error(
            'Aborting save for "${result.title}": PDF upload failed',
          );
          return null;
        }
      }

      String? midiUrl;
      if (result.hasMidi) {
        final midiBytes = await downloadFileBytes(result.midiUrl!);
        if (midiBytes != null) {
          midiUrl = await _uploadToSheetMusicBucket(
            bytes: midiBytes,
            fileName: '${_safeFileNameBase(result.title)}.mid',
            contentType: 'audio/midi',
          );
        }
        // A missing/failed MIDI download doesn't block the save -- the PDF
        // is the primary artifact and MIDI is a bonus when present.
      }

      final now = DateTime.now();
      final music = MusicModel(
        id: '',
        title: result.title,
        artist: result.composer ?? 'Traditional',
        composer: result.composer ?? 'Unknown',
        category: MusicCategory.swahili,
        difficulty: MusicDifficulty.intermediate,
        lyrics: '',
        musicNotes: '',
        sheetMusicUrl: pdfUrl,
        midiUrl: midiUrl,
        language: 'Swahili',
        createdAt: now,
        updatedAt: now,
        isPublic: true,
        sourceWebsite: 'swahilimusicnotes.com',
      );

      final success = await addMusic(music);
      return success ? music : null;
    } catch (e) {
      Logger.error('Error saving web music result: $e');
      return null;
    }
  }

  String _safeFileNameBase(String title) {
    final base = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return base.isEmpty ? 'song' : base;
  }

  // Delete music
  Future<bool> deleteMusic(String musicId) async {
    try {
      await _supabase.from('music').delete().eq('id', musicId);
      Logger.info('Music deleted successfully: $musicId');
      return true;
    } catch (e) {
      Logger.error('Error deleting music: $e');
      return false;
    }
  }

  // Get music by ID
  Future<MusicModel?> getMusicById(String musicId) async {
    try {
      final response = await _supabase
          .from('music')
          .select()
          .eq('id', musicId)
          .single();

      return MusicModel.fromJson(response);
    } catch (e) {
      Logger.error('Error fetching music by ID: $e');
      return null;
    }
  }

  // Get featured music
  Future<List<MusicModel>> getFeaturedMusic() async {
    try {
      final response = await _supabase
          .from('music')
          .select()
          .eq('is_public', true)
          .order('created_at', ascending: false)
          .limit(10);

      return (response as List)
          .map((json) => MusicModel.fromJson(json))
          .toList();
    } catch (e) {
      Logger.error('Error fetching featured music: $e');
      return MusicModelSample.getAllSampleMusic();
    }
  }

  // Get popular music (mock implementation)
  Future<List<MusicModel>> getPopularMusic() async {
    try {
      // In a real implementation, this would be based on view counts, likes, etc.
      final allMusic = await getPublicMusic();
      return allMusic.take(5).toList();
    } catch (e) {
      Logger.error('Error fetching popular music: $e');
      return [];
    }
  }

  // Helper methods for sample data
  List<MusicModel> _filterSampleMusicByCategory(MusicCategory category) {
    return MusicModelSample.getAllSampleMusic()
        .where((music) => music.category == category)
        .toList();
  }

  List<MusicModel> _filterSampleMusicByLanguage(String language) {
    return MusicModelSample.getAllSampleMusic()
        .where(
          (music) => music.language.toLowerCase() == language.toLowerCase(),
        )
        .toList();
  }

  List<MusicModel> _searchSampleMusic(String query) {
    final lowerQuery = query.toLowerCase();
    return MusicModelSample.getAllSampleMusic().where((music) {
      return music.title.toLowerCase().contains(lowerQuery) ||
          music.artist.toLowerCase().contains(lowerQuery) ||
          music.lyrics.toLowerCase().contains(lowerQuery);
    }).toList();
  }

  // Initialize sample data (for development/testing)
  Future<void> initializeSampleData() async {
    try {
      final existingMusic = await getPublicMusic();
      if (existingMusic.isEmpty) {
        final sampleMusic = MusicModelSample.getAllSampleMusic();
        for (final music in sampleMusic) {
          await addMusic(music);
        }
        Logger.info('Sample music data initialized');
      }
    } catch (e) {
      Logger.error('Error initializing sample data: $e');
    }
  }

  // Clear cache (if implementing caching)
  void clearCache() {
    // Implementation for clearing cached music data
    Logger.info('Music cache cleared');
  }
}
