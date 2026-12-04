import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/attendance_figures.dart';

/// Reads a choir's attendance totals, history and trends through the database
/// functions of migration 079. The database counts, so the numbers match
/// everywhere and are not cut at the server's 1,000-row limit.
class AttendanceSummaryService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Totals for the period, or null if they could not be read.
  Future<AttendanceSummary?> summary(String choirId, DateSpan span) async {
    try {
      final r = await _supabase.rpc(
        'attendance_period_summary',
        params: {
          'p_choir': choirId,
          'p_from': _day(span.from),
          'p_to': _day(span.to),
        },
      );
      return AttendanceSummary.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Attendance: summary: $e');
      return null;
    }
  }

  /// One page of sessions, newest first. Throws if the person may not see
  /// this choir's attendance, or the read fails.
  Future<SessionPage> sessions(
    String choirId, {
    DateSpan? span,
    String? query,
    String? type,
    int page = 0,
    int size = 20,
  }) async {
    final r = await _supabase.rpc(
      'attendance_sessions_page',
      params: {
        'p_choir': choirId,
        'p_from': span == null ? null : _day(span.from),
        'p_to': span == null ? null : _day(span.to),
        'p_query': (query ?? '').trim().isEmpty ? null : query!.trim(),
        'p_type': type,
        'p_limit': size,
        'p_offset': page * size,
      },
    );
    final j = Map<String, dynamic>.from(r as Map);
    return SessionPage(
      rows: [
        for (final s in (j['rows'] as List? ?? const []))
          SessionRow.fromJson(Map<String, dynamic>.from(s as Map)),
      ],
      total: (j['total'] as num?)?.toInt() ?? 0,
    );
  }

  /// Trends, activity types and members for the period; null if unreadable.
  Future<AttendanceAnalytics?> analytics(String choirId, DateSpan span) async {
    try {
      final r = await _supabase.rpc(
        'attendance_analytics',
        params: {
          'p_choir': choirId,
          'p_from': _day(span.from),
          'p_to': _day(span.to),
        },
      );
      return AttendanceAnalytics.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Attendance: analytics: $e');
      return null;
    }
  }
}
