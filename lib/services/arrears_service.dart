import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/arrears_model.dart';

/// The arrears report and reminders by group (migration 066).
class ArrearsService {
  SupabaseClient get _supabase => Supabase.instance.client;

  String _message(Object e) {
    if (e is PostgrestException && e.message.isNotEmpty) return e.message;
    return e.toString();
  }

  Future<({ArrearsReport? report, String? error})> load({
    required String anchorChoir,
    required String level,
    required String currency,
  }) async {
    try {
      final r = await _supabase.rpc(
        'arrears_report',
        params: {
          'p_anchor': anchorChoir,
          'p_level': level,
          'p_currency': currency,
        },
      );
      return (
        report: ArrearsReport.fromJson(Map<String, dynamic>.from(r as Map)),
        error: null,
      );
    } catch (e) {
      return (report: null, error: _message(e));
    }
  }

  Future<({ReminderOutcome? outcome, String? error})> remind({
    required String anchorChoir,
    required String level,
    required String currency,
    required ArrearsBucket bucket,
  }) async {
    try {
      final r = await _supabase.rpc(
        'remind_arrears',
        params: {
          'p_anchor': anchorChoir,
          'p_level': level,
          'p_currency': currency,
          'p_bucket': bucket.code,
        },
      );
      return (
        outcome: ReminderOutcome.fromJson(Map<String, dynamic>.from(r as Map)),
        error: null,
      );
    } catch (e) {
      return (outcome: null, error: _message(e));
    }
  }
}
