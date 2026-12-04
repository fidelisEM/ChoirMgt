import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/contribution_model.dart';

/// A member's own records. Row level security already limits payments and
/// attendance to the signed-in person; the user id filter makes that explicit.
class MyRecordsService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<Map<String, dynamic>>> attendance(String userId) async {
    try {
      final rows = await _supabase
          .from('attendance_records')
          .select('''
            id, status, absence_reason, recorded_at,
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

  /// Everything the person was asked to pay, in every choir they belong to,
  /// with how much of each has been counted. Rows are limited to their own
  /// memberships; the database also hides other people's.
  Future<List<ContributionBalance>> myBalances(String userId) async {
    try {
      final members = await _supabase
          .from('choir_members')
          .select('id')
          .eq('user_id', userId);
      final ids = [for (final m in members) m['id'] as String];
      if (ids.isEmpty) return [];
      final rows = await _supabase
          .from('contribution_balances')
          .select()
          .inFilter('member_id', ids);
      return rows
          .map<ContributionBalance>(ContributionBalance.fromJson)
          .toList()
        ..sort(
          (a, b) => (a.dueDate ?? DateTime(2100)).compareTo(
            b.dueDate ?? DateTime(2100),
          ),
        );
    } catch (e) {
      debugPrint('Could not load my contributions: $e');
      return [];
    }
  }

  /// The choirs the person belongs to, with their member id in each, for the
  /// statements they can see.
  Future<List<({String memberId, String choirId, String choirName})>>
  myMemberships(String userId) async {
    try {
      final rows = await _supabase
          .from('choir_members')
          .select('id, choir_id, choirs!choir_members_choir_id_fkey(name)')
          .eq('user_id', userId);
      return [
        for (final r in rows)
          (
            memberId: r['id'] as String,
            choirId: '${r['choir_id']}',
            choirName: '${(r['choirs'] as Map?)?['name'] ?? ''}',
          ),
      ];
    } catch (e) {
      debugPrint('Could not load my memberships: $e');
      return [];
    }
  }

  /// How much of each payment was counted towards a contribution, by payment
  /// id, in the currency the payment was made in.
  Future<Map<String, double>> countedByPayment(List<String> paymentIds) async {
    if (paymentIds.isEmpty) return {};
    try {
      final rows = await _supabase
          .from('payment_allocations')
          .select('payment_id, amount, payment_amount')
          .inFilter('payment_id', paymentIds);
      final out = <String, double>{};
      for (final r in rows) {
        final used = ((r['payment_amount'] ?? r['amount'] ?? 0) as num)
            .toDouble();
        final id = r['payment_id'] as String;
        out[id] = (out[id] ?? 0) + used;
      }
      return out;
    } catch (e) {
      debugPrint('Could not load what my payments counted towards: $e');
      return {};
    }
  }

  /// What the member still owes in [choirId], per currency: what they were
  /// asked for in contributions minus the payments allocated to them. The
  /// old stored balance on the member record is not used. Amounts in
  /// different currencies are kept apart, never added together.
  Future<Map<String, double>> outstandingBalanceByCurrency(
    String userId,
    String? choirId,
  ) async {
    if (choirId == null) return {};
    try {
      final member = await _supabase
          .from('choir_members')
          .select('id')
          .eq('user_id', userId)
          .eq('choir_id', choirId)
          .maybeSingle();
      if (member == null) return {};
      final rows = await _supabase
          .from('contribution_balances')
          .select('due, paid, currency, contribution_status')
          .eq('member_id', member['id'] as String);
      final owed = <String, double>{};
      for (final r in rows) {
        if (r['contribution_status'] != 'active') continue;
        final left = ((r['due'] ?? 0) as num) - ((r['paid'] ?? 0) as num);
        if (left > 0) {
          final currency = (r['currency'] as String?) ?? 'TZS';
          owed[currency] = (owed[currency] ?? 0) + left.toDouble();
        }
      }
      return owed;
    } catch (e) {
      debugPrint('Could not load my balance: $e');
      return {};
    }
  }
}
