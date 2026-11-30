import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/choir_payment_claim_model.dart';
import '../models/payment_claim_model.dart';

/// Payment reports from members and the treasurer's decisions on them
/// (migration 068). The database checks who may do what.
class ClaimService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const _select = '*, choirs!payment_claims_choir_id_fkey(name)';

  String _message(Object e) {
    if (e is PostgrestException && e.message.isNotEmpty) return e.message;
    return e.toString();
  }

  String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The person's own reports, newest first.
  Future<List<PaymentClaim>> mine(String userId) async {
    try {
      final rows = await _supabase
          .from('payment_claims')
          .select(_select)
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      return rows.map<PaymentClaim>(PaymentClaim.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load my payment reports: $e');
      return [];
    }
  }

  /// Reports waiting for a decision in every choir the person may decide for.
  Future<List<PaymentClaim>> waiting() async {
    try {
      final rows = await _supabase
          .from('payment_claims')
          .select(_select)
          .eq('status', 'pending')
          .order('created_at');
      return rows.map<PaymentClaim>(PaymentClaim.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the payment reports: $e');
      return [];
    }
  }

  Future<int> waitingCount() async {
    try {
      final rows = await _supabase
          .from('payment_claims')
          .select('id')
          .eq('status', 'pending');
      return rows.length;
    } catch (_) {
      return 0;
    }
  }

  Future<String?> submit({
    required String memberId,
    required double amount,
    required String currency,
    required String method,
    required String reference,
    required DateTime paidOn,
    required String note,
    String? proofPath,
    String? assignmentId,
    required String requestId,
  }) async {
    try {
      await _supabase.rpc(
        'submit_payment_claim',
        params: {
          'p_member': memberId,
          'p_amount': amount,
          'p_currency': currency,
          'p_method': method,
          'p_reference': reference,
          'p_paid_on': _day(paidOn),
          'p_note': note,
          'p_proof': proofPath,
          'p_assignment': assignmentId,
          'p_request_id': requestId,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Confirms or rejects a report. Returns an error message, or null.
  Future<String?> decide({
    required String claimId,
    required bool confirm,
    String? note,
    double? amount,
  }) async {
    try {
      await _supabase.rpc(
        'decide_payment_claim',
        params: {
          'p_claim': claimId,
          'p_confirm': confirm,
          'p_note': note,
          'p_amount': amount,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  static const _choirSelect =
      '*, choirs!choir_payment_claims_choir_id_fkey(name), '
      'contribution_choir_assignments!choir_payment_claims_assignment_id_fkey(contributions(title))';

  /// Reports from choirs, waiting for the unit's treasurer to decide.
  Future<List<ChoirPaymentClaim>> waitingChoir() async {
    try {
      // Only the reports this person may decide, not ones their own choir sent.
      final ids = [
        for (final r in (await _supabase.rpc('decidable_choir_claims')) as List)
          '$r',
      ];
      if (ids.isEmpty) return [];
      final rows = await _supabase
          .from('choir_payment_claims')
          .select(_choirSelect)
          .inFilter('id', ids)
          .order('created_at');
      return rows.map<ChoirPaymentClaim>(ChoirPaymentClaim.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the choir payment reports: $e');
      return [];
    }
  }

  Future<int> waitingChoirCount() async {
    try {
      return ((await _supabase.rpc('decidable_choir_claims')) as List).length;
    } catch (_) {
      return 0;
    }
  }

  /// A choir reports that it paid the unit that asked it. Returns an error
  /// message, or null.
  Future<String?> submitChoir({
    required String assignmentId,
    required double amount,
    required String currency,
    required String method,
    required String reference,
    required DateTime paidOn,
    required String note,
    String? proofPath,
    required String requestId,
  }) async {
    try {
      await _supabase.rpc(
        'submit_choir_payment_claim',
        params: {
          'p_assignment': assignmentId,
          'p_amount': amount,
          'p_currency': currency,
          'p_method': method,
          'p_reference': reference,
          'p_paid_on': _day(paidOn),
          'p_note': note,
          'p_proof': proofPath,
          'p_request_id': requestId,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> decideChoir({
    required String claimId,
    required bool confirm,
    String? note,
    double? amount,
  }) async {
    try {
      await _supabase.rpc(
        'decide_choir_payment_claim',
        params: {
          'p_claim': claimId,
          'p_confirm': confirm,
          'p_note': note,
          'p_amount': amount,
        },
      );
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  Future<String?> cancel(String claimId) async {
    try {
      await _supabase.rpc('cancel_payment_claim', params: {'p_claim': claimId});
      return null;
    } catch (e) {
      return _message(e);
    }
  }

  /// Stores the picture of the payment message and returns its path, or null
  /// when it could not be stored (the report can still be sent without it).
  Future<String?> uploadProof({
    required String choirId,
    required String requestId,
    required Uint8List bytes,
  }) async {
    try {
      final path = '$choirId/$requestId.png';
      await _supabase.storage.from('payment-proofs').uploadBinary(path, bytes);
      return path;
    } on StorageException catch (e) {
      // The same form sent again after the picture was already stored.
      if (e.statusCode == '409' || e.message.toLowerCase().contains('exists')) {
        return '$choirId/$requestId.png';
      }
      debugPrint('Could not upload the proof picture: $e');
      return null;
    } catch (e) {
      debugPrint('Could not upload the proof picture: $e');
      return null;
    }
  }

  Future<String?> proofUrl(String path) async {
    try {
      return await _supabase.storage
          .from('payment-proofs')
          .createSignedUrl(path, 3600);
    } catch (e) {
      debugPrint('Could not open the proof picture: $e');
      return null;
    }
  }
}
