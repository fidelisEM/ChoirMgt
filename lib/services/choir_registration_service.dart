import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/choir_model.dart';
import '../models/choir_registration_model.dart';
import '../utils/choir_codes.dart';
import 'choir_service.dart';
import '../models/choir_member_model.dart';
import 'member_service.dart';

/// Requests to register a choir (migration 041). Anyone can ask; account
/// Admins and Super Admins answer.
class ChoirRegistrationService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const _select =
      '*, users!choir_registration_requests_requested_by_fkey(full_name, email)';

  /// Sends a request. Returns null when it worked, otherwise 'duplicate' (the
  /// person already has an open request for this name) or 'failed'.
  Future<String?> create({
    required String userId,
    required String choirName,
    String acronym = '',
    String country = '',
    String diocese = '',
    String parish = '',
    String decania = '',
    String contactPhone = '',
    String message = '',
  }) async {
    try {
      await _supabase.from('choir_registration_requests').insert({
        'requested_by': userId,
        'choir_name': choirName.trim(),
        if (normaliseAcronym(acronym).length >= 2)
          'acronym': normaliseAcronym(acronym),
        'country': country.trim(),
        'diocese': diocese.trim(),
        'parish': parish.trim(),
        'decania': decania.trim(),
        'contact_phone': contactPhone.trim(),
        'message': message.trim(),
      });
      return null;
    } on PostgrestException catch (e) {
      debugPrint('Could not send the choir request: $e');
      return e.code == '23505' ? 'duplicate' : 'failed';
    } catch (e) {
      debugPrint('Could not send the choir request: $e');
      return 'failed';
    }
  }

  /// The person's own requests, newest first.
  Future<List<ChoirRegistrationRequest>> mine(String userId) async {
    try {
      final rows = await _supabase
          .from('choir_registration_requests')
          .select(_select)
          .eq('requested_by', userId)
          .order('created_at', ascending: false);
      return rows
          .map<ChoirRegistrationRequest>(ChoirRegistrationRequest.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load your choir requests: $e');
      return [];
    }
  }

  /// Every request still waiting, oldest first, for the administrators.
  Future<List<ChoirRegistrationRequest>> pending() async {
    try {
      final rows = await _supabase
          .from('choir_registration_requests')
          .select(_select)
          .eq('status', 'pending')
          .order('created_at');
      return rows
          .map<ChoirRegistrationRequest>(ChoirRegistrationRequest.fromJson)
          .toList();
    } catch (e) {
      debugPrint('Could not load choir requests: $e');
      return [];
    }
  }

  Future<int> pendingCount() async => (await pending()).length;

  Future<bool> cancel(String id) async {
    try {
      final rows = await _supabase
          .from('choir_registration_requests')
          .update({'status': 'cancelled'})
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not withdraw the choir request: $e');
      return false;
    }
  }

  Future<bool> reject(
    String id, {
    required String reason,
    required String handledBy,
  }) async {
    try {
      final rows = await _supabase
          .from('choir_registration_requests')
          .update({
            'status': 'rejected',
            'response': reason.trim(),
            'handled_by': handledBy,
            'handled_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not decline the choir request: $e');
      return false;
    }
  }

  /// Registers the choir, with the requester as its admin and leader, then
  /// marks the request approved. The database issues the choir number. If the
  /// choir was made but marking the request failed, approving again will not
  /// make a second choir. Returns null when it worked, otherwise
  /// 'acronym' (not valid), 'choir' (the choir could not be made) or 'mark'
  /// (the choir was made but the request could not be updated).
  Future<String?> approve(
    ChoirRegistrationRequest request, {
    required String acronym,
    required String handledBy,
  }) async {
    final clean = normaliseAcronym(acronym);
    if (!isValidAcronym(clean)) return 'acronym';

    var choirId = request.choirId;
    if (choirId == null) {
      try {
        choirId = await ChoirService().createChoir(
          ChoirModel(
            id: '',
            name: request.choirName,
            description: '',
            leaderId: request.requestedBy,
            adminId: request.requestedBy,
            createdAt: DateTime.now(),
            country: request.country,
            diocese: request.diocese,
            parish: request.parish,
            decania: request.decania,
            acronym: clean,
          ),
        );
      } catch (e) {
        debugPrint('Could not register the choir: $e');
        return 'choir';
      }
    }

    // The requester runs the choir, so they are its first member too: the
    // choir does not start out empty, and they get the first member ID. If
    // this fails the choir is still registered; they can add themselves.
    try {
      final members = MemberService();
      final already = await members.isUserAlreadyMember(
        userId: request.requestedBy,
        choirId: choirId,
      );
      if (!already) {
        await members.addMemberToChoir(
          userId: request.requestedBy,
          choirId: choirId,
          registrationNumber: await members.generateRegistrationNumber(choirId),
          role: MemberRole.admin,
        );
      }
    } catch (e) {
      debugPrint('Could not add the requester as the first member: $e');
    }

    try {
      final rows = await _supabase
          .from('choir_registration_requests')
          .update({
            'status': 'approved',
            'choir_id': choirId,
            'handled_by': handledBy,
            'handled_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', request.id)
          .select('id');
      return rows.isEmpty ? 'mark' : null;
    } catch (e) {
      debugPrint('Could not mark the choir request approved: $e');
      return 'mark';
    }
  }
}
