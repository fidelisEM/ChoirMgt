import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A member's own records. Row level security already limits payments and
/// attendance to the signed-in person; the user id filter makes that explicit.
class MyRecordsService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<Map<String, dynamic>>> attendance(String userId) async {
    try {
      final rows = await _supabase
          .from('attendance_records')
          .select('''
            id, status, recorded_at,
            attendance_sessions!attendance_records_session_id_fkey (
              date, title, event_type
            )
          ''')
          .eq('user_id', userId)
          .order('recorded_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Could not load my attendance: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> payments(String userId) async {
    try {
      final rows = await _supabase
          .from('payments')
          .select('*, choirs!payments_choir_id_fkey (name)')
          .eq('user_id', userId)
          .order('payment_date', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Could not load my payments: $e');
      return [];
    }
  }

  /// What the member still owes in [choirId], from their member record.
  Future<double> outstandingBalance(String userId, String? choirId) async {
    if (choirId == null) return 0;
    try {
      final row = await _supabase
          .from('choir_members')
          .select('outstanding_fees')
          .eq('user_id', userId)
          .eq('choir_id', choirId)
          .maybeSingle();
      return (row?['outstanding_fees'] as num?)?.toDouble() ?? 0;
    } catch (e) {
      debugPrint('Could not load my balance: $e');
      return 0;
    }
  }
}
