import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/payment_method_model.dart';

/// How a choir says its members can pay (migration 071). Everyone in the choir
/// reads it; only people who manage its payments change it.
class PaymentInfoService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<PaymentMethodInfo>> methods(
    String choirId, {
    bool activeOnly = true,
  }) async {
    try {
      var query = _supabase
          .from('payment_methods')
          .select()
          .eq('choir_id', choirId);
      if (activeOnly) query = query.eq('active', true);
      final rows = await query.order('sort').order('created_at');
      return rows.map<PaymentMethodInfo>(PaymentMethodInfo.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load how to pay: $e');
      return [];
    }
  }

  /// Adds or changes one. Returns an error message, or null.
  Future<String?> save({
    required String choirId,
    String? id,
    required String kind,
    required String provider,
    required String number,
    required String name,
    required String note,
    bool active = true,
  }) async {
    try {
      await _supabase.rpc(
        'save_payment_method',
        params: {
          'p_choir': choirId,
          'p_id': id,
          'p_kind': kind,
          'p_provider': provider,
          'p_number': number,
          'p_name': name,
          'p_note': note,
          'p_active': active,
        },
      );
      return null;
    } catch (e) {
      if (e is PostgrestException && e.message.isNotEmpty) return e.message;
      return e.toString();
    }
  }
}
