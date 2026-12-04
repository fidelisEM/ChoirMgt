import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/choir_settings.dart';

/// Reads and saves a choir's settings and message templates. Only the choir's
/// admin or leader can save; the database refuses anyone else.
class ChoirSettingsService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// The choir's settings, the defaults when it has saved none. Null when they
  /// could not be read.
  Future<ChoirSettings?> load(String choirId) async {
    try {
      final row = await _supabase
          .from('choir_settings')
          .select()
          .eq('choir_id', choirId)
          .maybeSingle();
      return row == null ? const ChoirSettings() : ChoirSettings.fromJson(row);
    } catch (e) {
      debugPrint('Could not load the choir settings: $e');
      return null;
    }
  }

  Future<bool> save(String choirId, ChoirSettings s) async {
    try {
      await _supabase.rpc(
        'save_choir_settings',
        params: {
          'p_choir': choirId,
          'p_grace_minutes': s.graceMinutes,
          'p_remind_events': s.remindEvents,
          'p_event_hours': s.eventReminderHours,
          'p_remind_contributions': s.remindContributions,
          'p_contribution_days': s.contributionReminderDays,
        },
      );
      return true;
    } catch (e) {
      debugPrint('Could not save the choir settings: $e');
      return false;
    }
  }

  /// The templates the choir wrote itself, by key. Null when unreadable.
  Future<Map<String, MessageTemplate>?> customTemplates(String choirId) async {
    try {
      final rows = await _supabase
          .from('message_templates')
          .select('key, subject, body')
          .eq('choir_id', choirId);
      return {
        for (final r in rows)
          '${r['key']}': MessageTemplate(
            key: '${r['key']}',
            subject: '${r['subject']}',
            body: '${r['body']}',
            custom: true,
          ),
      };
    } catch (e) {
      debugPrint('Could not load the templates: $e');
      return null;
    }
  }

  Future<List<MessageTemplate>> templates(String choirId) async =>
      mergedTemplates(await customTemplates(choirId) ?? const {});

  Future<bool> saveTemplate(
    String choirId,
    String key,
    String subject,
    String body,
  ) async {
    try {
      await _supabase.rpc(
        'save_message_template',
        params: {
          'p_choir': choirId,
          'p_key': key,
          'p_subject': subject,
          'p_body': body,
        },
      );
      return true;
    } catch (e) {
      debugPrint('Could not save the template: $e');
      return false;
    }
  }

  Future<bool> resetTemplate(String choirId, String key) async {
    try {
      await _supabase.rpc(
        'reset_message_template',
        params: {'p_choir': choirId, 'p_key': key},
      );
      return true;
    } catch (e) {
      debugPrint('Could not reset the template: $e');
      return false;
    }
  }
}
