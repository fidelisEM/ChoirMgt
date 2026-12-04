import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../utils/event_directory.dart';
import '../utils/event_helpers.dart';
import '../utils/paged_query.dart';
import 'attendance_service.dart';

/// Events, categories and responses. Who may do what is decided by the
/// database (migration 025); the app only hides what a person cannot use.
class EventService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const _eventSelect = '*, event_categories(id, key, name, color)';

  Future<List<EventCategory>> categories(String choirId) async {
    try {
      final rows = await _supabase
          .from('event_categories')
          .select()
          .or('choir_id.is.null,choir_id.eq.$choirId')
          .order('name');
      return rows.map<EventCategory>(EventCategory.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load event categories: $e');
      return [];
    }
  }

  Future<bool> addCategory({
    required String choirId,
    required String name,
    required String color,
    required bool registrationDefault,
  }) async {
    try {
      await _supabase.from('event_categories').insert({
        'choir_id': choirId,
        'key': name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_'),
        'name': name.trim(),
        'color': color,
        'registration_default': registrationDefault,
      });
      return true;
    } catch (e) {
      debugPrint('Could not add the category: $e');
      return false;
    }
  }

  Future<bool> deleteCategory(String id) async {
    try {
      final rows = await _supabase
          .from('event_categories')
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the category: $e');
      return false;
    }
  }

  static String _iso(DateTime d) => d.toUtc().toIso8601String();

  /// The choir's event counts, or null when they cannot be read. The
  /// database counts and works out each event's phase from its own clock.
  Future<EventSummary?> summary(String choirId) async {
    try {
      final r = await _supabase.rpc(
        'events_summary',
        params: {'p_choir': choirId},
      );
      return EventSummary.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Events: summary: $e');
      return null;
    }
  }

  /// One page of events that match [query]. Throws if the person may not see
  /// this choir's events, or the read fails.
  Future<EventPage> page(String choirId, EventQuery query) async {
    final r = await _supabase.rpc(
      'events_page',
      params: {
        'p_choir': choirId,
        'p_phase': query.phase,
        'p_category': query.categoryId,
        'p_from': query.from == null ? null : _iso(query.from!),
        'p_to': query.to == null ? null : _iso(query.to!),
        'p_query': query.text.trim().isEmpty ? null : query.text.trim(),
        'p_venue': query.venue.trim().isEmpty ? null : query.venue.trim(),
        'p_organizer': query.organizer.trim().isEmpty
            ? null
            : query.organizer.trim(),
        'p_sort': query.sort.value,
        'p_desc': query.descending,
        'p_limit': query.pageSize,
        'p_offset': query.page * query.pageSize,
      },
    );
    return EventPage.fromJson(Map<String, dynamic>.from(r as Map));
  }

  /// Every event that matches [query], all pages, for an export.
  Future<List<EventModel>> all(String choirId, EventQuery query) async {
    final out = <EventModel>[];
    for (var p = 0; ; p++) {
      final next = await page(choirId, query.copyWith(page: p, pageSize: 200));
      out.addAll(next.rows);
      if (out.length >= next.total || next.rows.isEmpty) return out;
    }
  }

  /// What was changed about an event, newest first, with who changed it. Empty
  /// for someone who may not see it, or when it cannot be read.
  Future<List<EventChange>> history(String eventId, {int limit = 40}) async {
    try {
      final rows = await _supabase
          .from('event_audit')
          .select('field, old_value, new_value, changed_at, changed_by')
          .eq('event_id', eventId)
          .order('changed_at', ascending: false)
          .limit(limit);
      final ids = {
        for (final r in rows)
          if (r['changed_by'] != null) '${r['changed_by']}',
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        final users = await _supabase
            .from('users')
            .select('id, full_name')
            .inFilter('id', ids.toList());
        for (final u in users) {
          names['${u['id']}'] = '${u['full_name'] ?? ''}';
        }
      }
      return [
        for (final r in rows)
          EventChange(
            field: '${r['field']}',
            at:
                DateTime.tryParse('${r['changed_at']}')?.toLocal() ??
                DateTime.now(),
            oldValue: r['old_value'] as String?,
            newValue: r['new_value'] as String?,
            by: names['${r['changed_by']}'],
          ),
      ];
    } catch (e) {
      debugPrint('Events: history: $e');
      return const [];
    }
  }

  /// One event, fresh from the database; null when it cannot be read.
  Future<EventModel?> one(String eventId) async {
    try {
      final row = await _supabase
          .from('events')
          .select(_eventSelect)
          .eq('id', eventId)
          .maybeSingle();
      return row == null ? null : EventModel.fromJson(row);
    } catch (e) {
      debugPrint('Could not load the event: $e');
      return null;
    }
  }

  Future<List<EventModel>> events(String choirId) async {
    try {
      // Read in pages, ordered by a unique column too: ascending by
      // starts_at alone, a choir that has built up past the server's
      // 1,000-row cap would have every future event silently cut off,
      // since the oldest rows sort first.
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('events')
            .select(_eventSelect)
            .eq('choir_id', choirId)
            .order('starts_at')
            .order('id')
            .range(from, to),
      );
      return rows.map<EventModel>(EventModel.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load events: $e');
      return [];
    }
  }

  Map<String, dynamic> _row(EventModel e, {required String createdBy}) => {
    'choir_id': e.choirId,
    'category_id': e.categoryId,
    'title': e.title.trim(),
    'description': e.description.trim(),
    'venue': e.venue.trim(),
    'address': e.address.trim().isEmpty ? null : e.address.trim(),
    'organizer': e.organizer.trim().isEmpty ? null : e.organizer.trim(),
    'contact': e.contact.trim().isEmpty ? null : e.contact.trim(),
    'starts_at': e.startsAt.toUtc().toIso8601String(),
    'ends_at': e.endsAt?.toUtc().toIso8601String(),
    'status': e.status.name,
    'registration_required': e.registrationRequired,
    'registration_deadline': e.registrationDeadline?.toUtc().toIso8601String(),
    'capacity': e.registrationRequired ? e.capacity : null,
    'links': [for (final l in e.links) l.toJson()],
    'series_id': e.seriesId,
    'created_by': createdBy,
  };

  /// Creates [event], and weekly repeats of it when [repeatWeeks] is above
  /// one. Repeats share a series id. Returns how many were created.
  Future<int> create(
    EventModel event, {
    required String createdBy,
    int repeatWeeks = 1,
  }) async {
    try {
      final starts = weeklyOccurrences(event.startsAt, repeatWeeks);
      final seriesId = repeatWeeks > 1 ? const Uuid().v4() : null;
      final length = event.endsAt?.difference(event.startsAt);
      final deadlineLead = event.registrationDeadline == null
          ? null
          : event.startsAt.difference(event.registrationDeadline!);

      final rows = [
        for (final start in starts)
          _row(
            EventModel(
              id: '',
              choirId: event.choirId,
              categoryId: event.categoryId,
              title: event.title,
              description: event.description,
              venue: event.venue,
              startsAt: start,
              endsAt: length == null ? null : start.add(length),
              status: event.status,
              registrationRequired: event.registrationRequired,
              registrationDeadline: deadlineLead == null
                  ? null
                  : start.subtract(deadlineLead),
              capacity: event.capacity,
              links: event.links,
              seriesId: seriesId,
            ),
            createdBy: createdBy,
          ),
      ];
      await _supabase.from('events').insert(rows);
      return rows.length;
    } catch (e) {
      debugPrint('Could not create the event: $e');
      return 0;
    }
  }

  Future<bool> update(EventModel event, {required String createdBy}) async {
    try {
      final row = _row(event, createdBy: createdBy)
        ..remove('created_by')
        ..remove('series_id');
      final rows = await _supabase
          .from('events')
          .update(row)
          .eq('id', event.id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not update the event: $e');
      return false;
    }
  }

  Future<bool> cancel(String eventId, String reason) async {
    try {
      final rows = await _supabase
          .from('events')
          .update({
            'status': 'cancelled',
            'cancelled_reason': reason.trim().isEmpty ? null : reason.trim(),
          })
          .eq('id', eventId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not cancel the event: $e');
      return false;
    }
  }

  Future<bool> delete(String eventId) async {
    try {
      final rows = await _supabase
          .from('events')
          .delete()
          .eq('id', eventId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the event: $e');
      return false;
    }
  }

  /// Every response to one event. Members only get their own back.
  Future<List<EventRsvp>> rsvps(String eventId) async {
    try {
      final rows = await _supabase
          .from('event_rsvps')
          .select('*, users!event_rsvps_user_id_fkey(full_name,email)')
          .eq('event_id', eventId)
          .order('responded_at');
      return rows.map<EventRsvp>(EventRsvp.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load responses: $e');
      return [];
    }
  }

  /// Totals only, so members can see how many places are left without
  /// reading each other's responses.
  Future<RegistrationSummary> counts(String eventId, {int? capacity}) async {
    try {
      final json = await _supabase.rpc(
        'event_registration_counts',
        params: {'p_event': eventId},
      );
      final map = Map<String, dynamic>.from(json as Map);
      return RegistrationSummary(
        going: (map['going'] ?? 0) as int,
        waitlisted: (map['waitlisted'] ?? 0) as int,
        notGoing: (map['not_going'] ?? 0) as int,
        maybe: (map['maybe'] ?? 0) as int,
        capacity: capacity,
      );
    } catch (e) {
      debugPrint('Could not load the registration totals: $e');
      return RegistrationSummary(
        going: 0,
        waitlisted: 0,
        notGoing: 0,
        maybe: 0,
        capacity: capacity,
      );
    }
  }

  /// The signed-in member's own responses, by event id.
  Future<Map<String, EventRsvp>> myRsvps(String userId) async {
    try {
      final rows = await _supabase
          .from('event_rsvps')
          .select()
          .eq('user_id', userId);
      return {
        for (final r in rows.map<EventRsvp>(EventRsvp.fromJson)) r.eventId: r,
      };
    } catch (e) {
      debugPrint('Could not load my responses: $e');
      return {};
    }
  }

  /// Returns null on success, or the database's message (the deadline passed,
  /// the event was cancelled...).
  Future<String?> respond({
    required String eventId,
    required String userId,
    required RsvpResponse response,
  }) async {
    try {
      await _supabase.from('event_rsvps').upsert({
        'event_id': eventId,
        'user_id': userId,
        'response': response.value,
      }, onConflict: 'event_id,user_id');
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  /// Makes an attendance session for [event] and links the two. Registration
  /// and attendance stay separate records: nothing is copied from the RSVPs.
  /// Makes (or finds) the event's attendance session in one locked database
  /// step and returns its id, or null if it could not be done.
  Future<String?> startAttendance(String eventId) async {
    try {
      final id = await _supabase.rpc(
        'start_event_attendance',
        params: {'p_event': eventId},
      );
      return '$id';
    } catch (e) {
      debugPrint('Could not start the attendance session: $e');
      return null;
    }
  }

  Future<AttendanceSessionModel?> createAttendanceSession(
    EventModel event, {
    required String leaderId,
  }) async {
    try {
      // One locked step in the database: it returns the event's session if it
      // has one, or makes and links it, so two taps never make two.
      final id = await startAttendance(event.id);
      if (id == null) return null;
      final sessions = await AttendanceService().getSessions(event.choirId);
      return sessions.where((s) => s.id == id).firstOrNull;
    } catch (e) {
      debugPrint('Could not create the attendance session: $e');
      return null;
    }
  }

  /// Status of each member's attendance in a session, by user id.
  Future<Map<String, String>> attendanceByUser(String sessionId) async {
    try {
      final rows = await _supabase
          .from('attendance_records')
          .select('user_id, status')
          .eq('session_id', sessionId);
      return {
        for (final r in rows)
          (r['user_id'] ?? '') as String: (r['status'] ?? '') as String,
      };
    } catch (e) {
      debugPrint('Could not load attendance for the event: $e');
      return {};
    }
  }
}
