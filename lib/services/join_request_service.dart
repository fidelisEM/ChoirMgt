import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';
import '../utils/logger.dart';

class JoinRequestService {
  factory JoinRequestService() => _instance;
  JoinRequestService._internal();
  static final JoinRequestService _instance = JoinRequestService._internal();

  SupabaseClient get _supabase => Supabase.instance.client;

  static const _select =
      '*, users!choir_join_requests_user_id_fkey(full_name,email,phone_number), '
      'choirs(name)';

  /// Returns false when the person already has a pending request or the insert
  /// is refused.
  Future<bool> createRequest({
    required String choirId,
    required String userId,
    String? message,
  }) async {
    try {
      await _supabase.from('choir_join_requests').insert({
        'choir_id': choirId,
        'user_id': userId,
        'message': message,
      });
      return true;
    } catch (e) {
      Logger.error('Error creating join request: $e');
      return false;
    }
  }

  Future<List<JoinRequestModel>> getChoirRequests(
    String choirId, {
    JoinRequestStatus? status,
  }) async {
    var query = _supabase
        .from('choir_join_requests')
        .select(_select)
        .eq('choir_id', choirId);
    if (status != null) query = query.eq('status', status.name);
    final rows = await query.order('created_at', ascending: false);
    return rows.map<JoinRequestModel>(JoinRequestModel.fromJson).toList();
  }

  Future<List<JoinRequestModel>> getMyRequests(String userId) async {
    final rows = await _supabase
        .from('choir_join_requests')
        .select(_select)
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return rows.map<JoinRequestModel>(JoinRequestModel.fromJson).toList();
  }

  /// How many requests are waiting for each of [choirIds]. Choirs with none
  /// are left out.
  Future<Map<String, int>> getPendingCounts(List<String> choirIds) async {
    if (choirIds.isEmpty) return {};
    try {
      final rows = await _supabase
          .from('choir_join_requests')
          .select('choir_id')
          .eq('status', JoinRequestStatus.pending.name)
          .inFilter('choir_id', choirIds);
      return countByChoir(rows);
    } catch (e) {
      Logger.error('Error counting pending join requests: $e');
      return {};
    }
  }

  @visibleForTesting
  static Map<String, int> countByChoir(List<dynamic> rows) {
    final counts = <String, int>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['choir_id'];
      if (id is String && id.isNotEmpty) counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts;
  }

  /// Ids of the choirs this person is an active member of. A former member
  /// may ask to join again.
  Future<Set<String>> getMyChoirIds(String userId) async {
    final rows = await _supabase
        .from('choir_members')
        .select('choir_id')
        .eq('user_id', userId)
        .eq('status', 'active');
    return rows.map<String>((r) => (r['choir_id'] ?? '') as String).toSet();
  }

  /// Approves a request on the server: the person becomes a member and the
  /// request is marked approved together, or neither happens. The server also
  /// refuses anyone answering their own request, or without the right to.
  /// Returns null when it worked, otherwise the reason to show.
  Future<String?> approve(String requestId) async {
    try {
      await _supabase.rpc(
        'approve_join_request',
        params: {'p_request': requestId},
      );
      return null;
    } on PostgrestException catch (e) {
      Logger.error('Error approving join request: ${e.message}');
      return e.message;
    } catch (e) {
      Logger.error('Error approving join request: $e');
      return '$e';
    }
  }

  /// Rejects a request, with an optional [response] the person can read.
  /// Returns null when it worked, otherwise the reason to show.
  Future<String?> reject(String requestId, {String? response}) async {
    try {
      await _supabase.rpc(
        'reject_join_request',
        params: {'p_request': requestId, 'p_response': response},
      );
      return null;
    } on PostgrestException catch (e) {
      Logger.error('Error rejecting join request: ${e.message}');
      return e.message;
    } catch (e) {
      Logger.error('Error rejecting join request: $e');
      return '$e';
    }
  }

  Future<bool> cancel(String requestId) async {
    try {
      final updated = await _supabase
          .from('choir_join_requests')
          .update({'status': JoinRequestStatus.cancelled.name})
          .eq('id', requestId)
          .eq('status', 'pending')
          .select('id');
      return updated.isNotEmpty;
    } catch (e) {
      Logger.error('Error cancelling join request: $e');
      return false;
    }
  }
}
