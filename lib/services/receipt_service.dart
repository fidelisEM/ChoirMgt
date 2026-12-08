import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/receipt_assets.dart';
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

  /// The signature and stamp that were on a member receipt when it was issued,
  /// or null when it had none.
  Future<ReceiptAssets?> assets(
    String paymentId, {
    required bool isChoir,
  }) async {
    if (isChoir) return null;
    try {
      final r = await _supabase.rpc(
        'get_receipt_assets',
        params: {'p_kind': 'member', 'p_payment': paymentId},
      );
      if (r == null) return null;
      return ReceiptAssets.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Could not load the receipt signature: $e');
      return null;
    }
  }

  /// The signature and stamp that new receipts of a choir will carry.
  Future<ReceiptAssets?> currentAssets(String choirId) async {
    try {
      final row = await _supabase
          .from('receipt_assets')
          .select()
          .eq('choir_id', choirId)
          .eq('active', true)
          .maybeSingle();
      return row == null ? null : ReceiptAssets.fromJson(row);
    } catch (e) {
      debugPrint('Could not load the receipt setup: $e');
      return null;
    }
  }

  /// Saves the signature, stamp and signatory for new receipts. A picture left
  /// null is kept as it was; pass an empty list to remove it. Returns an error
  /// message, or null.
  Future<String?> saveAssets({
    required String choirId,
    Uint8List? signature,
    Uint8List? stamp,
    bool removeSignature = false,
    bool removeStamp = false,
    String? name,
    String? title,
    String? language,
  }) async {
    String? enc(Uint8List? b, bool remove) =>
        remove ? '' : (b == null ? null : base64Encode(b));
    try {
      await _supabase.rpc(
        'save_receipt_assets',
        params: {
          'p_choir': choirId,
          'p_signature': enc(signature, removeSignature),
          'p_stamp': enc(stamp, removeStamp),
          'p_name': name,
          'p_title': title,
          'p_language': language,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  String _message(Object e) {
    if (e is PostgrestException && e.message.isNotEmpty) return e.message;
    return e.toString();
  }
}
