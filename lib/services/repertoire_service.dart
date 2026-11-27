import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/paged_query.dart';
import '../models/models.dart';

/// The choir's own song list and its service programmes. Who may change them
/// is decided by the database (migration 031).
class RepertoireService {
  SupabaseClient get _supabase => Supabase.instance.client;

  // ----------------------------------------------------------------- songs
  Future<List<ChoirSong>> songs(String choirId) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('choir_songs')
            .select()
            .eq('choir_id', choirId)
            .order('title')
            .order('id')
            .range(from, to),
      );
      return rows.map<ChoirSong>(ChoirSong.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the song list: $e');
      return [];
    }
  }

  Map<String, dynamic> _songRow(ChoirSong s) => {
    'choir_id': s.choirId,
    'title': s.title.trim(),
    'composer': s.composer.trim(),
    'category': s.category,
    'language': s.language.trim(),
    'musical_key': s.musicalKey.trim(),
    'rhythm': s.rhythm.trim(),
  };

  /// Adds a song, or changes it when it already has an id. Returns an error
  /// message, or null when it worked.
  Future<String?> saveSong(ChoirSong song, {required String createdBy}) async {
    try {
      if (song.id.isEmpty) {
        await _supabase.from('choir_songs').insert({
          ..._songRow(song),
          'created_by': createdBy,
        });
      } else {
        final rows = await _supabase
            .from('choir_songs')
            .update(_songRow(song))
            .eq('id', song.id)
            .select('id');
        if (rows.isEmpty) return 'not-allowed';
      }
      return null;
    } on PostgrestException catch (e) {
      // 23505 is a duplicate title and composer.
      return e.code == '23505' ? 'duplicate' : e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<bool> setArchived(String id, bool archived) async {
    try {
      final rows = await _supabase
          .from('choir_songs')
          .update({'archived': archived})
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not archive the song: $e');
      return false;
    }
  }

  Future<bool> deleteSong(String id) async {
    try {
      final rows = await _supabase
          .from('choir_songs')
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the song: $e');
      return false;
    }
  }

  /// Archives several songs at once: they leave the active list but stay on
  /// record and in the programmes that use them. Returns how many were archived.
  Future<int> archiveSongs(List<String> ids) async {
    var done = 0;
    try {
      for (var i = 0; i < ids.length; i += 100) {
        final rows = await _supabase
            .from('choir_songs')
            .update({'archived': true})
            .inFilter('id', ids.skip(i).take(100).toList())
            .select('id');
        done += rows.length;
      }
    } catch (e) {
      debugPrint('Could not archive the songs: $e');
    }
    return done;
  }

  /// Deletes several songs at once. Returns how many were removed.
  Future<int> deleteSongs(List<String> ids) async {
    var removed = 0;
    try {
      for (var i = 0; i < ids.length; i += 100) {
        final rows = await _supabase
            .from('choir_songs')
            .delete()
            .inFilter('id', ids.skip(i).take(100).toList())
            .select('id');
        removed += rows.length;
      }
    } catch (e) {
      debugPrint('Could not delete the songs: $e');
    }
    return removed;
  }

  /// Saves a batch of new songs. Returns how many went in.
  Future<int> importSongs(
    List<ChoirSong> songs, {
    required String createdBy,
  }) async {
    var saved = 0;
    try {
      for (var i = 0; i < songs.length; i += 100) {
        final chunk = songs.skip(i).take(100).toList();
        await _supabase.from('choir_songs').insert([
          for (final s in chunk) {..._songRow(s), 'created_by': createdBy},
        ]);
        saved += chunk.length;
      }
    } catch (e) {
      debugPrint('Could not import the songs: $e');
    }
    return saved;
  }

  // ----------------------------------------------------------- programmes
  Future<List<ServiceProgramme>> programmes(String choirId) async {
    try {
      final rows = await _supabase
          .from('service_programmes')
          .select()
          .eq('choir_id', choirId)
          .order('service_date', ascending: false);
      return rows.map<ServiceProgramme>(ServiceProgramme.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the programmes: $e');
      return [];
    }
  }

  Map<String, dynamic> _programmeRow(ServiceProgramme p) => {
    'choir_id': p.choirId,
    'title': p.title.trim(),
    'service_date': p.serviceDate.toIso8601String().split('T').first,
    'service_time': p.serviceTime == null ? null : '${p.timeText}:00',
    'venue': p.venue.trim(),
    'notes': p.notes.trim(),
    'service_type': p.serviceType,
  };

  /// Saves the programme and returns its id, or null when it failed.
  Future<String?> saveProgramme(
    ServiceProgramme p, {
    required String createdBy,
  }) async {
    try {
      if (p.id.isEmpty) {
        final row = await _supabase
            .from('service_programmes')
            .insert({..._programmeRow(p), 'created_by': createdBy})
            .select('id')
            .single();
        return row['id'] as String;
      }
      final rows = await _supabase
          .from('service_programmes')
          .update(_programmeRow(p))
          .eq('id', p.id)
          .select('id');
      return rows.isEmpty ? null : p.id;
    } catch (e) {
      debugPrint('Could not save the programme: $e');
      return null;
    }
  }

  Future<bool> deleteProgramme(String id) async {
    try {
      final rows = await _supabase
          .from('service_programmes')
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the programme: $e');
      return false;
    }
  }

  Future<List<ProgrammeItem>> items(String programmeId) async {
    try {
      final rows = await _supabase
          .from('programme_items')
          .select()
          .eq('programme_id', programmeId)
          .order('position');
      return rows.map<ProgrammeItem>(ProgrammeItem.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the programme items: $e');
      return [];
    }
  }

  /// Replaces the programme's items with [items], in this order.
  Future<bool> saveItems(String programmeId, List<ProgrammeItem> items) async {
    try {
      await _supabase
          .from('programme_items')
          .delete()
          .eq('programme_id', programmeId);
      if (items.isEmpty) return true;
      await _supabase.from('programme_items').insert([
        for (var i = 0; i < items.length; i++)
          {
            'programme_id': programmeId,
            'position': i,
            'part': items[i].part,
            // The first song also goes in the old single-song columns.
            'song_id': items[i].songs.firstOrNull?.songId,
            'song_title': items[i].songs.firstOrNull?.title.trim() ?? '',
            'composer': items[i].songs.firstOrNull?.composer.trim() ?? '',
            'musical_key': items[i].songs.firstOrNull?.musicalKey.trim() ?? '',
            'songs': [for (final s in items[i].songs) s.toJson()],
            'leader': items[i].leader.trim(),
            'notes': items[i].notes.trim(),
          },
      ]);
      return true;
    } catch (e) {
      debugPrint('Could not save the programme items: $e');
      return false;
    }
  }

  // ---------------------------------------------------------- event songs
  Future<List<EventSong>> eventSongs(String eventId) async {
    try {
      final rows = await _supabase
          .from('event_songs')
          .select()
          .eq('event_id', eventId)
          .order('position');
      return rows.map<EventSong>(EventSong.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the event songs: $e');
      return [];
    }
  }

  /// Attaches songs from Our List to an event, after those already there.
  Future<bool> addEventSongs(
    String eventId,
    List<ChoirSong> songs, {
    required int startAt,
  }) async {
    if (songs.isEmpty) return true;
    try {
      await _supabase.from('event_songs').insert([
        for (var i = 0; i < songs.length; i++)
          {
            'event_id': eventId,
            'position': startAt + i,
            'song_id': songs[i].id,
            'title': songs[i].title,
            'composer': songs[i].composer,
            'musical_key': songs[i].musicalKey,
            'rhythm': songs[i].rhythm,
          },
      ]);
      return true;
    } catch (e) {
      debugPrint('Could not add the event songs: $e');
      return false;
    }
  }

  Future<bool> removeEventSong(String id) async {
    try {
      final rows = await _supabase
          .from('event_songs')
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not remove the event song: $e');
      return false;
    }
  }
}
