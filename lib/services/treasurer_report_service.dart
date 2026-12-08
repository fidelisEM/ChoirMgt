import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/treasurer_report_model.dart';

/// Loads the treasurer's report (migration 057). The database checks that the
/// person is Treasurer of the unit and gathers the figures.
class TreasurerReportService {
  SupabaseClient get _supabase => Supabase.instance.client;

  String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<({TreasurerReport? report, String? error})> load({
    required String anchorChoir,
    required String level,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final result = await _supabase.rpc(
        'treasurer_report',
        params: {
          'p_anchor': anchorChoir,
          'p_level': level,
          'p_from': _day(from),
          'p_to': _day(to),
        },
      );
      return (
        report: TreasurerReport.fromJson(
          Map<String, dynamic>.from(result as Map),
        ),
        error: null,
      );
    } on PostgrestException catch (e) {
      return (report: null, error: e.message);
    } catch (e) {
      return (report: null, error: e.toString());
    }
  }
}
