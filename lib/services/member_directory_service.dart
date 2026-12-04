import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/member_directory.dart';

/// Reads and changes a choir's members through the database functions of
/// migration 078. The database searches, sorts and pages, hides phone and
/// email from people who may not see them, and records every change.
class MemberDirectoryService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const maxPage = 200;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> _params(String choirId, MemberQuery q) => {
    'p_choir': choirId,
    'p_query': q.text.trim().isEmpty ? null : q.text.trim(),
    'p_status': q.status,
    'p_voice': q.voice,
    'p_role': q.role,
    'p_from': q.joinedFrom == null ? null : _day(q.joinedFrom!),
    'p_to': q.joinedTo == null ? null : _day(q.joinedTo!),
    'p_sort': q.sort.value,
    'p_desc': q.descending,
    'p_limit': q.pageSize,
    'p_offset': q.page * q.pageSize,
  };

  /// One page of the choir's members that match [query]. Throws when the
  /// person may not see this choir's members, or the read fails.
  Future<MemberPage> page(String choirId, MemberQuery query) async {
    final result = await _supabase.rpc(
      'members_page',
      params: _params(choirId, query),
    );
    return pageFromJson(choirId, Map<String, dynamic>.from(result as Map));
  }

  @visibleForTesting
  static MemberPage pageFromJson(String choirId, Map<String, dynamic> j) =>
      MemberPage(
        rows: [
          for (final r in (j['rows'] as List? ?? const []))
            MemberRow.fromJson(choirId, Map<String, dynamic>.from(r as Map)),
        ],
        total: (j['total'] as num?)?.toInt() ?? 0,
        canSeeContact: j['contact'] == true,
      );

  /// Every member that matches [query], for an export: all the pages, so a
  /// long list is not cut. Rows come in the order asked for.
  Future<List<MemberRow>> all(String choirId, MemberQuery query) async {
    final out = <MemberRow>[];
    var page = 0;
    while (true) {
      final next = await this.page(
        choirId,
        query.copyWith(page: page, pageSize: maxPage),
      );
      out.addAll(next.rows);
      page++;
      if (out.length >= next.total || next.rows.isEmpty) return out;
    }
  }

  /// The choir's counts, or null when they cannot be read.
  Future<MemberSummary?> summary(String choirId) async {
    try {
      final result = await _supabase.rpc(
        'members_summary',
        params: {'p_choir': choirId},
      );
      return MemberSummary.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (e) {
      debugPrint('Members: summary: $e');
      return null;
    }
  }

  /// Sets the status of [ids] together: all change or none. Inactive and
  /// suspended need a [reason]. [error] is the reason to show when it failed;
  /// [changed] counts members whose status really changed (those already in
  /// that status are left alone).
  Future<({int changed, String? error})> setStatus(
    List<String> ids,
    String status, {
    String? reason,
  }) => _run('set_members_status', {
    'p_members': ids,
    'p_status': status,
    'p_reason': reason,
  });

  /// Sets (or clears, with null) the voice part of [ids] together.
  Future<({int changed, String? error})> setVoicePart(
    List<String> ids,
    String? voice,
  ) => _run('set_members_voice_part', {'p_members': ids, 'p_voice': voice});

  Future<({int changed, String? error})> _run(
    String function,
    Map<String, dynamic> params,
  ) async {
    try {
      final result = await _supabase.rpc(function, params: params);
      return (changed: result is num ? result.toInt() : 0, error: null);
    } on PostgrestException catch (e) {
      debugPrint('Members: $function: ${e.message}');
      return (changed: 0, error: e.message);
    } catch (e) {
      debugPrint('Members: $function: $e');
      return (changed: 0, error: '$e');
    }
  }

  /// What has been changed about a member, newest first, with who changed it.
  /// Empty for someone who may not see it, or when it cannot be read.
  Future<List<MemberChange>> history(String memberId, {int limit = 30}) async {
    try {
      final rows = await _supabase
          .from('choir_member_audit')
          .select('field, old_value, new_value, reason, changed_at, changed_by')
          .eq('member_id', memberId)
          .order('changed_at', ascending: false)
          .limit(limit);
      final ids = {
        for (final r in rows)
          if (r['changed_by'] != null) '${r['changed_by']}',
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        final users = await _supabase
            .from('users')
            .select('id, full_name')
            .inFilter('id', ids.toList());
        for (final u in users) {
          names['${u['id']}'] = '${u['full_name'] ?? ''}';
        }
      }
      return [
        for (final r in rows)
          MemberChange(
            field: '${r['field']}',
            at:
                DateTime.tryParse('${r['changed_at']}')?.toLocal() ??
                DateTime.now(),
            oldValue: r['old_value'] as String?,
            newValue: r['new_value'] as String?,
            reason: r['reason'] as String?,
            by: names['${r['changed_by']}'],
          ),
      ];
    } catch (e) {
      debugPrint('Members: history: $e');
      return const [];
    }
  }
}
