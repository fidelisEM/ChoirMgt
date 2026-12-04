import '../utils/report_dates.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/paged_query.dart';
import '../models/models.dart';

/// The board's records. Everything here is limited by the database to the
/// people who manage governance in the choir (migration 028).
class GovernanceService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<T>> _list<T>(
    String table,
    String choirId,
    T Function(Map<String, dynamic>) parse, {
    required String orderBy,
    bool ascending = false,
  }) async {
    try {
      final rows = await _supabase
          .from(table)
          .select()
          .eq('choir_id', choirId)
          .order(orderBy, ascending: ascending);
      return rows.map<T>(parse).toList();
    } catch (e) {
      debugPrint('Could not load $table: $e');
      return [];
    }
  }

  Future<bool> _save(
    String table,
    Map<String, dynamic> row, {
    String? id,
  }) async {
    try {
      if (id == null || id.isEmpty) {
        await _supabase.from(table).insert(row);
        return true;
      }
      final rows = await _supabase
          .from(table)
          .update(row)
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not save to $table: $e');
      return false;
    }
  }

  Future<bool> _delete(String table, String id) async {
    try {
      final rows = await _supabase
          .from(table)
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete from $table: $e');
      return false;
    }
  }

  // ------------------------------------------------------------ meetings
  Future<List<BoardMeeting>> meetings(String choirId) => _list(
    'board_meetings',
    choirId,
    BoardMeeting.fromJson,
    orderBy: 'held_at',
  );

  Future<bool> saveMeeting(BoardMeeting m, {required String createdBy}) =>
      _save('board_meetings', {
        'choir_id': m.choirId,
        'title': m.title.trim(),
        'kind': m.kind,
        if (m.meetingType != null) 'meeting_type': m.meetingType,
        'committee_id': m.committeeId,
        'ends_at': m.endsAt?.toUtc().toIso8601String(),
        if (m.state != null) 'state': m.state,
        'held_at': m.heldAt.toUtc().toIso8601String(),
        'venue': m.venue.trim(),
        'agenda': m.agenda.trim(),
        'minutes': m.minutes.trim(),
        'status': m.approved ? 'approved' : 'draft',
        if (m.id.isEmpty) 'created_by': createdBy,
      }, id: m.id);

  Future<bool> deleteMeeting(String id) => _delete('board_meetings', id);

  // --------------------------------------------------------- resolutions
  Future<List<BoardResolution>> resolutions(String choirId) => _list(
    'board_resolutions',
    choirId,
    BoardResolution.fromJson,
    orderBy: 'created_at',
  );

  Future<bool> saveResolution(BoardResolution r, {required String createdBy}) =>
      _save('board_resolutions', {
        'choir_id': r.choirId,
        'meeting_id': r.meetingId,
        'title': r.title.trim(),
        'description': r.description.trim(),
        'status': r.status.value,
        'resolution_no': (r.resolutionNo ?? '').trim().isEmpty
            ? null
            : r.resolutionNo!.trim(),
        'committee_id': r.committeeId,
        'responsible_id': r.responsibleId,
        'deadline': r.deadline?.toIso8601String().split('T').first,
        'implementation_notes': r.implementationNotes.trim(),
        'decided_at': r.status.isPending
            ? null
            : (r.decidedAt ?? DateTime.now()).toUtc().toIso8601String(),
        if (r.id.isEmpty) 'created_by': createdBy,
      }, id: r.id);

  Future<bool> deleteResolution(String id) => _delete('board_resolutions', id);

  Future<List<ResolutionVote>> votes(String resolutionId) async {
    try {
      final rows = await _supabase
          .from('resolution_votes')
          .select()
          .eq('resolution_id', resolutionId);
      return rows.map<ResolutionVote>(ResolutionVote.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load votes: $e');
      return [];
    }
  }

  /// Casts or changes the signed-in member's vote.
  Future<bool> vote(String resolutionId, String userId, String vote) async {
    try {
      await _supabase.from('resolution_votes').upsert({
        'resolution_id': resolutionId,
        'user_id': userId,
        'vote': vote,
        'voted_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'resolution_id,user_id');
      return true;
    } catch (e) {
      debugPrint('Could not record the vote: $e');
      return false;
    }
  }

  // ---------------------------------------------------------- objectives
  Future<List<BoardObjective>> objectives(String choirId) => _list(
    'board_objectives',
    choirId,
    BoardObjective.fromJson,
    orderBy: 'year',
  );

  Future<bool> saveObjective(BoardObjective o) => _save('board_objectives', {
    'choir_id': o.choirId,
    'year': o.year,
    'title': o.title.trim(),
    'description': o.description.trim(),
    'progress': o.progress,
    'status': o.status,
    'owner_id': o.ownerId,
  }, id: o.id);

  Future<bool> deleteObjective(String id) => _delete('board_objectives', id);

  // --------------------------------------------------------------- risks
  Future<List<BoardRisk>> risks(String choirId) =>
      _list('board_risks', choirId, BoardRisk.fromJson, orderBy: 'created_at');

  Future<bool> saveRisk(BoardRisk r) => _save('board_risks', {
    'choir_id': r.choirId,
    'title': r.title.trim(),
    'description': r.description.trim(),
    'likelihood': r.likelihood,
    'impact': r.impact,
    'status': r.status,
    'owner_id': r.ownerId,
    'mitigation': r.mitigation.trim(),
  }, id: r.id);

  Future<bool> deleteRisk(String id) => _delete('board_risks', id);

  // ------------------------------------------------------------- finance
  /// The year's completed payments in total, for the board's overview. Only
  /// the sum is used; individual payments are not shown.
  Future<double> collectedThisYear(String choirId, int year) async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('payments')
            .select('id, amount')
            .eq('choir_id', choirId)
            .eq('status', 'completed')
            .gte('payment_date', periodStart(DateTime(year)))
            .lt('payment_date', periodStart(DateTime(year + 1)))
            .order('id')
            .range(from, to),
      );
      return rows.fold<double>(
        0,
        (sum, r) => sum + ((r['amount'] as num?)?.toDouble() ?? 0),
      );
    } catch (e) {
      debugPrint('Could not total the collections: $e');
      return 0;
    }
  }

  Future<int> activeMemberCount(String choirId) async {
    try {
      final rows = await _supabase
          .from('choir_members')
          .select('id')
          .eq('choir_id', choirId)
          .eq('status', 'active');
      return rows.length;
    } catch (e) {
      debugPrint('Could not count members: $e');
      return 0;
    }
  }
}
