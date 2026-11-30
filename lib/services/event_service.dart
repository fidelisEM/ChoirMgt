import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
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
  Future<AttendanceSessionModel?> createAttendanceSession(
    EventModel event, {
    required String leaderId,
  }) async {
    try {
      final session = await AttendanceService().createSession(
        choirId: event.choirId,
        leaderId: leaderId,
        date: event.startsAt,
        startTime: event.startsAt,
        eventType: _eventTypeFor(event.category),
        title: event.title,
        description: event.description.isEmpty ? null : event.description,
      );
      await _supabase
          .from('events')
          .update({'attendance_session_id': session.id})
          .eq('id', event.id);
      return session;
    } catch (e) {
      debugPrint('Could not create the attendance session: $e');
      return null;
    }
  }

  static EventType _eventTypeFor(EventCategory? category) {
    switch (category?.key) {
      case 'rehearsal':
        return EventType.rehearsal;
      case 'mass':
        return EventType.service;
      case 'meeting':
        return EventType.meeting;
      default:
        return EventType.other;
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
