import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/inapp_notification.dart';

/// The signed-in person's notifications. The database only lets them see,
/// mark read and delete their own (migration 037).
class InAppNotificationService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<AppNotification>> recent({int limit = 60}) async {
    try {
      final rows = await _supabase
          .from('app_notifications')
          .select()
          .order('created_at', ascending: false)
          .limit(limit);
      return rows.map<AppNotification>(AppNotification.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load notifications: $e');
      return [];
    }
  }

  /// Sends an in-app message to some members of a choir. Returns how many
  /// people received it, or null when it could not be sent.
  Future<int?> sendMessage({
    required String choirId,
    required List<String> userIds,
    required String subject,
    required String body,
  }) async {
    try {
      final sent = await _supabase.rpc(
        'send_choir_message',
        params: {
          'p_choir': choirId,
          'p_users': userIds,
          'p_subject': subject,
          'p_body': body,
        },
      );
      return (sent as num?)?.toInt() ?? 0;
    } catch (e) {
      debugPrint('Could not send the message: $e');
      return null;
    }
  }

  Future<bool> markRead(String id) async {
    try {
      await _supabase
          .from('app_notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Could not mark the notification read: $e');
      return false;
    }
  }

  Future<bool> markAllRead() async {
    try {
      await _supabase
          .from('app_notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .isFilter('read_at', null);
      return true;
    } catch (e) {
      debugPrint('Could not mark all notifications read: $e');
      return false;
    }
  }

  Future<bool> delete(String id) async {
    try {
      await _supabase.from('app_notifications').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Could not delete the notification: $e');
      return false;
    }
  }
}
