import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Requests members send to their choir's leaders, and the leaders' answers.
class MemberRequestService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const _select =
      '*, users!member_requests_user_id_fkey(full_name,email)';

  Future<bool> create({
    required String? choirId,
    required String userId,
    required MemberRequestType type,
    required String subject,
    required String message,
    String? refId,
    String? subtype,
    bool urgent = false,
    bool anonymous = false,
  }) async {
    try {
      await _supabase.from('member_requests').insert({
        'subtype': subtype,
        'priority': urgent ? 'urgent' : 'normal',
        'is_anonymous': anonymous,
        'choir_id': choirId,
        'user_id': userId,
        'type': type.value,
        'subject': subject,
        'message': message.trim(),
        'ref_id': refId,
      });
      return true;
    } catch (e) {
      debugPrint('Could not send the request: $e');
      return false;
    }
  }

  Future<List<MemberRequestModel>> mine(String userId) async {
    try {
      final rows = await _supabase
          .from('member_requests')
          .select(_select)
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      return rows.map<MemberRequestModel>(MemberRequestModel.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load my requests: $e');
      return [];
    }
  }

  /// Requests the signed-in person may act on. Row level security already
  /// limits them to the kinds they handle; [choirIds] narrows it to choirs.
  Future<List<MemberRequestModel>> forStaff(List<String> choirIds) async {
    if (choirIds.isEmpty) return [];
    try {
      final rows = await _supabase
          .from('member_requests')
          .select(_select)
          .inFilter('choir_id', choirIds)
          .order('created_at', ascending: false);
      return rows.map<MemberRequestModel>(MemberRequestModel.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load member requests: $e');
      return [];
    }
  }

  /// Whether a row changed (row level security refuses silently).
  Future<bool> respond({
    required String requestId,
    required MemberRequestStatus status,
    required String reviewerId,
    String? response,
  }) async {
    try {
      final rows = await _supabase
          .from('member_requests')
          .update({
            'status': status.value,
            'response': response,
            'handled_by': reviewerId,
            'handled_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', requestId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not answer the request: $e');
      return false;
    }
  }

  Future<List<MemberRequestMessage>> messages(String requestId) async {
    try {
      final rows = await _supabase
          .from('member_request_messages')
          .select()
          .eq('request_id', requestId)
          .order('created_at');
      return rows
          .map<MemberRequestMessage>(MemberRequestMessage.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load the replies: $e');
      return [];
    }
  }

  Future<bool> addMessage({
    required String requestId,
    required String senderId,
    required bool fromStaff,
    required String body,
  }) async {
    try {
      await _supabase.from('member_request_messages').insert({
        'request_id': requestId,
        'sender_id': senderId,
        'from_staff': fromStaff,
        'body': body.trim(),
      });
      return true;
    } catch (e) {
      debugPrint('Could not send the reply: $e');
      return false;
    }
  }

  /// The officer takes the case: it is theirs and under review.
  Future<bool> take(String requestId, String officerId) async {
    try {
      final rows = await _supabase
          .from('member_requests')
          .update({
            'assigned_to': officerId,
            'status': 'in_review',
            'handled_by': officerId,
            'handled_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', requestId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not take the case: $e');
      return false;
    }
  }

  Future<List<MemberRequestNote>> notes(String requestId) async {
    try {
      final rows = await _supabase
          .from('member_request_notes')
          .select()
          .eq('request_id', requestId)
          .order('created_at');
      return rows.map<MemberRequestNote>(MemberRequestNote.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the case notes: $e');
      return [];
    }
  }

  Future<bool> addNote({
    required String requestId,
    required String authorId,
    required String body,
  }) async {
    try {
      await _supabase.from('member_request_notes').insert({
        'request_id': requestId,
        'author_id': authorId,
        'body': body.trim(),
      });
      return true;
    } catch (e) {
      debugPrint('Could not save the note: $e');
      return false;
    }
  }

  /// The signed-in member's own record in a choir, for the membership card.
  Future<Map<String, dynamic>?> myMembership(
    String userId,
    String? choirId,
  ) async {
    try {
      var query = _supabase
          .from('choir_members')
          .select(
            'registration_number, status, join_date, role, level, metadata, show_in_directory, '
            'choir_id, choirs!choir_members_choir_id_fkey(name)',
          )
          .eq('user_id', userId);
      if (choirId != null) query = query.eq('choir_id', choirId);
      return await query.limit(1).maybeSingle();
    } catch (e) {
      debugPrint('Could not load my membership: $e');
      return null;
    }
  }
}
