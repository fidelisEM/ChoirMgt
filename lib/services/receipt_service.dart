import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/receipt_model.dart';

/// The result of asking for a receipt: the receipt, or why there is none.
class ReceiptResult {
  const ReceiptResult({this.data, this.error});

  final ReceiptData? data;
  final String? error;
}

/// Official receipts (migration 056). The database decides who may issue,
/// reissue or void one, numbers them, and refuses a receipt for a payment that
/// is not confirmed.
class ReceiptService {
  SupabaseClient get _supabase => Supabase.instance.client;

  String _kind(bool isChoir) => isChoir ? 'choir' : 'member';

  /// Issues the receipt for a confirmed payment, or returns the one already
  /// issued.
  Future<ReceiptResult> issue(String paymentId, {required bool isChoir}) =>
      _run('issue_receipt', {'p_kind': _kind(isChoir), 'p_payment': paymentId});

  /// An issued receipt, for the payer or a manager; no data when none has been
  /// issued yet.
  Future<ReceiptResult> get(String paymentId, {required bool isChoir}) =>
      _run('get_receipt', {'p_kind': _kind(isChoir), 'p_payment': paymentId});

  /// Reissues a copy with the same number, with a reason; it is logged.
  Future<ReceiptResult> reissue(
    String paymentId, {
    required bool isChoir,
    required String reason,
  }) => _run('reissue_receipt', {
    'p_kind': _kind(isChoir),
    'p_payment': paymentId,
    'p_reason': reason,
  });

  /// Voids a receipt, with a reason; it is logged and stays on record.
  Future<String?> voidReceipt(
    String paymentId, {
    required bool isChoir,
    required String reason,
  }) async {
    try {
      await _supabase.rpc(
        'void_receipt',
        params: {
          'p_kind': _kind(isChoir),
          'p_payment': paymentId,
          'p_reason': reason,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// What the public check shows for a receipt code; null when there is no
  /// such receipt. Anyone may call this.
  Future<Map<String, dynamic>?> verify(String code) async {
    try {
      final rows = await _supabase.rpc(
        'verify_receipt',
        params: {'p_code': code},
      );
      final list = rows as List;
      return list.isEmpty ? null : Map<String, dynamic>.from(list.first as Map);
    } catch (e) {
      debugPrint('Could not verify the receipt: $e');
      return null;
    }
  }

  Future<ReceiptResult> _run(String fn, Map<String, dynamic> params) async {
    try {
      final result = await _supabase.rpc(fn, params: params);
      if (result == null) return const ReceiptResult();
      return ReceiptResult(
        data: ReceiptData.fromJson(Map<String, dynamic>.from(result as Map)),
      );
    } catch (e) {
      return ReceiptResult(error: _message(e));
    }
  }

  String _message(Object e) {
    if (e is PostgrestException && e.message.isNotEmpty) return e.message;
    return e.toString();
  }
}
