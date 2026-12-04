import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../utils/governance_directory.dart';

/// Board terms, office bearers, committees, meeting attendance, documents,
/// elections and the history, through the tables and functions of migration
/// 082. The database decides who may read or change what; this class only
/// asks, and returns the database's own reason when it refuses.
class GovernanceDirectoryService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String? _blank(String? v) =>
      v == null || v.trim().isEmpty ? null : v.trim();

  Future<String?> _run(Future<dynamic> Function() run, String what) async {
    try {
      await run();
      return null;
    } on PostgrestException catch (e) {
      debugPrint('Governance: could not $what: ${e.message}');
      return e.message;
    } catch (e) {
      debugPrint('Governance: could not $what: $e');
      return '$e';
    }
  }

  // ------------------------------------------------------------ positions

  Future<List<GovPosition>> positions(String choirId, {String? body}) async {
    try {
      var q = _supabase
          .from('governance_positions')
          .select()
          .eq('choir_id', choirId);
      if (body != null) q = q.eq('body', body);
      final rows = await q.order('sort').order('name');
      return rows.map<GovPosition>(GovPosition.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: positions: $e');
      return [];
    }
  }

  /// Adds the usual positions for any body the choir has not set up. Returns
  /// the reason on refusal, otherwise null.
  Future<String?> seedPositions(String choirId) => _run(
    () => _supabase.rpc(
      'seed_governance_positions',
      params: {'p_choir': choirId},
    ),
    'set up positions',
  );

  Future<String?> savePosition({
    String? id,
    required String choirId,
    required String body,
    required String name,
    String? nameSw,
    int? seats,
    bool active = true,
  }) => _run(() async {
    final row = {
      'name': name.trim(),
      'name_sw': _blank(nameSw),
      'seats': seats,
      'is_active': active,
    };
    if (id == null) {
      await _supabase.from('governance_positions').insert({
        ...row,
        'choir_id': choirId,
        'body': body,
        'key': 'x${const Uuid().v4().substring(0, 8)}',
        'sort': 200,
      });
    } else {
      await _supabase.from('governance_positions').update(row).eq('id', id);
    }
  }, 'save the position');

  // --------------------------------------------------------- appointments

  /// One page of appointments. Throws if the person may not see this choir's
  /// governance, or the read fails.
  Future<GovPage> appointments(
    String choirId, {
    String? body,
    String? committeeId,
    String scope = 'current',
    String? positionId,
    String? memberId,
    DateTime? from,
    DateTime? to,
    String? query,
    int limit = 50,
    int offset = 0,
  }) async {
    final r = await _supabase.rpc(
      'governance_appointments_page',
      params: {
        'p_choir': choirId,
        'p_body': body,
        'p_committee': committeeId,
        'p_scope': scope,
        'p_position': positionId,
        'p_member': memberId,
        'p_from': from == null ? null : _day(from),
        'p_to': to == null ? null : _day(to),
        'p_query': (query ?? '').trim().isEmpty ? null : query!.trim(),
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    return GovPage.fromJson(Map<String, dynamic>.from(r as Map));
  }

  /// All matching appointments, every page, for a report.
  Future<List<GovAppointment>> allAppointments(
    String choirId, {
    String? body,
    String? committeeId,
    String scope = 'all',
  }) async {
    final out = <GovAppointment>[];
    for (var o = 0; ; o += 200) {
      final page = await appointments(
        choirId,
        body: body,
        committeeId: committeeId,
        scope: scope,
        limit: 200,
        offset: o,
      );
      out.addAll(page.rows);
      if (out.length >= page.total || page.rows.isEmpty) return out;
    }
  }

  Future<String?> addAppointment({
    required String choirId,
    required String body,
    required String positionId,
    required String memberId,
    required DateTime appointedOn,
    required DateTime termStart,
    required String createdBy,
    DateTime? termEnd,
    String? committeeId,
    String type = 'appointment',
    String? reference,
    String? notes,
    String? electionId,
    String? documentId,
  }) => _run(
    () => _supabase.from('governance_appointments').insert({
      'choir_id': choirId,
      'body': body,
      'committee_id': committeeId,
      'position_id': positionId,
      'member_id': memberId,
      'appointment_type': type,
      'appointed_on': _day(appointedOn),
      'term_start': _day(termStart),
      'term_end': termEnd == null ? null : _day(termEnd),
      'reference': _blank(reference),
      'notes': _blank(notes),
      'election_id': electionId,
      'document_id': documentId,
      'created_by': createdBy,
    }),
    'add the appointment',
  );

  /// Changes the terms and notes of an appointment. Who holds which seat can
  /// not change: end it and make a new one.
  Future<String?> updateAppointment(
    String id, {
    DateTime? termEnd,
    bool clearTermEnd = false,
    DateTime? termStart,
    String? reference,
    String? notes,
    String? type,
  }) => _run(
    () => _supabase
        .from('governance_appointments')
        .update({
          if (termEnd != null) 'term_end': _day(termEnd),
          if (clearTermEnd) 'term_end': null,
          if (termStart != null) 'term_start': _day(termStart),
          if (reference != null) 'reference': _blank(reference),
          if (notes != null) 'notes': _blank(notes),
          if (type != null) 'appointment_type': type,
        })
        .eq('id', id),
    'update the appointment',
  );

  /// Ends an appointment and keeps it on record. [status] is term_completed,
  /// resigned, removed or suspended (or active, to reinstate a suspension).
  Future<String?> endAppointment(
    String id,
    String status, {
    DateTime? endedOn,
    String? reason,
  }) => _run(
    () => _supabase.rpc(
      'end_governance_appointment',
      params: {
        'p_id': id,
        'p_status': status,
        'p_ended_on': endedOn == null ? null : _day(endedOn),
        'p_reason': reason,
      },
    ),
    'end the appointment',
  );

  Future<({int count, String? error})> completeExpired(String choirId) async {
    try {
      final n = await _supabase.rpc(
        'complete_expired_governance_terms',
        params: {'p_choir': choirId},
      );
      return (count: n is num ? n.toInt() : 0, error: null);
    } on PostgrestException catch (e) {
      return (count: 0, error: e.message);
    } catch (e) {
      return (count: 0, error: '$e');
    }
  }

  // ----------------------------------------------------------- committees

  Future<List<GovCommittee>> committees(String choirId) async {
    try {
      final rows = await _supabase
          .from('governance_committees')
          .select()
          .eq('choir_id', choirId)
          .order('name');
      return rows.map<GovCommittee>(GovCommittee.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: committees: $e');
      return [];
    }
  }

  Future<String?> saveCommittee({
    String? id,
    required String choirId,
    required String name,
    String description = '',
    String responsibilities = '',
    String? status,
    String? createdBy,
  }) => _run(() async {
    final row = {
      'name': name.trim(),
      'description': description.trim(),
      'responsibilities': responsibilities.trim(),
      if (status != null) 'status': status,
      if (status == 'dissolved') 'dissolved_on': _day(DateTime.now()),
    };
    if (id == null) {
      await _supabase.from('governance_committees').insert({
        ...row,
        'choir_id': choirId,
        'created_by': createdBy,
      });
    } else {
      await _supabase.from('governance_committees').update(row).eq('id', id);
    }
  }, 'save the committee');

  // ------------------------------------------------------------- overview

  Future<GovOverview?> overview(String choirId) async {
    try {
      final r = await _supabase.rpc(
        'governance_overview',
        params: {'p_choir': choirId},
      );
      return GovOverview.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Governance: overview: $e');
      return null;
    }
  }

  /// The history of changes, newest first, optionally one kind of record and
  /// a year.
  Future<List<GovChange>> changes(
    String choirId, {
    String? entity,
    int? year,
    int limit = 100,
  }) async {
    try {
      var q = _supabase
          .from('governance_audit')
          .select()
          .eq('choir_id', choirId);
      if (entity != null) q = q.eq('entity', entity);
      if (year != null) {
        q = q
            .gte('changed_at', DateTime.utc(year).toIso8601String())
            .lt('changed_at', DateTime.utc(year + 1).toIso8601String());
      }
      final rows = await q.order('changed_at', ascending: false).limit(limit);
      final ids = {
        for (final r in rows)
          if (r['changed_by'] != null) '${r['changed_by']}',
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        try {
          final users = await _supabase
              .from('users')
              .select('id, full_name')
              .inFilter('id', ids.toList());
          for (final u in users) {
            names['${u['id']}'] = '${u['full_name'] ?? ''}';
          }
        } catch (_) {}
      }
      return [
        for (final r in rows)
          GovChange.fromJson({...r, 'by': names['${r['changed_by']}']}),
      ];
    } catch (e) {
      debugPrint('Governance: changes: $e');
      return const [];
    }
  }

  /// The history of one record (an appointment, a meeting, a resolution).
  Future<List<GovChange>> changesFor(String entity, String id) async {
    try {
      final rows = await _supabase
          .from('governance_audit')
          .select()
          .eq('entity', entity)
          .eq('entity_id', id)
          .order('changed_at', ascending: false)
          .limit(50);
      final ids = {
        for (final r in rows)
          if (r['changed_by'] != null) '${r['changed_by']}',
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        try {
          final users = await _supabase
              .from('users')
              .select('id, full_name')
              .inFilter('id', ids.toList());
          for (final u in users) {
            names['${u['id']}'] = '${u['full_name'] ?? ''}';
          }
        } catch (_) {}
      }
      return [
        for (final r in rows)
          GovChange.fromJson({...r, 'by': names['${r['changed_by']}']}),
      ];
    } catch (e) {
      debugPrint('Governance: changes for: $e');
      return const [];
    }
  }

  // ------------------------------------------------------------- meetings

  Future<String?> cancelMeeting(String meetingId, String reason) => _run(
    () => _supabase.rpc(
      'cancel_governance_meeting',
      params: {'p_meeting': meetingId, 'p_reason': reason},
    ),
    'cancel the meeting',
  );

  Future<({int count, String? error})> invite(String meetingId) async {
    try {
      final n = await _supabase.rpc(
        'invite_governance_meeting',
        params: {'p_meeting': meetingId},
      );
      return (count: n is num ? n.toInt() : 0, error: null);
    } on PostgrestException catch (e) {
      return (count: 0, error: e.message);
    } catch (e) {
      return (count: 0, error: '$e');
    }
  }

  Future<List<MeetingMark>> marks(String meetingId) async {
    try {
      final rows = await _supabase
          .from('governance_meeting_attendance')
          .select()
          .eq('meeting_id', meetingId);
      return rows.map<MeetingMark>(MeetingMark.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: marks: $e');
      return [];
    }
  }

  /// Every mark of the choir's meetings, for reports.
  Future<List<MeetingMark>> choirMarks(String choirId) async {
    try {
      final rows = await _supabase
          .from('governance_meeting_attendance')
          .select('*, board_meetings!inner(choir_id)')
          .eq('board_meetings.choir_id', choirId);
      return rows.map<MeetingMark>(MeetingMark.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: choir marks: $e');
      return [];
    }
  }

  Future<String?> setMark(
    String meetingId,
    String memberId,
    String status, {
    String? reason,
    required String by,
  }) => _run(
    () => _supabase.from('governance_meeting_attendance').upsert({
      'meeting_id': meetingId,
      'member_id': memberId,
      'status': status,
      'reason': status == 'excused' ? _blank(reason) : null,
      'noted_by': by,
      'noted_at': DateTime.now().toUtc().toIso8601String(),
    }),
    'record attendance',
  );

  // ------------------------------------------------------------ documents

  Future<List<GovDocument>> documents(
    String choirId, {
    String? category,
    bool archived = false,
  }) async {
    try {
      var q = _supabase
          .from('governance_documents')
          .select()
          .eq('choir_id', choirId);
      if (category != null) q = q.eq('category', category);
      q = archived
          ? q.not('archived_at', 'is', null)
          : q.filter('archived_at', 'is', null);
      final rows = await q.order('uploaded_at', ascending: false);
      return rows.map<GovDocument>(GovDocument.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: documents: $e');
      return [];
    }
  }

  /// Stores the file in the private bucket and records it. A new version of a
  /// document passes [supersedes]: the old one is archived and the version
  /// number goes up. Returns null on success, otherwise the reason.
  Future<String?> uploadDocument({
    required String choirId,
    required String title,
    required String category,
    required Uint8List bytes,
    required String fileName,
    required String uploadedBy,
    String description = '',
    String access = 'governance',
    String? mimeType,
    String? committeeId,
    String? meetingId,
    GovDocument? supersedes,
  }) async {
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '$choirId/${const Uuid().v4()}_$safe';
    try {
      await _supabase.storage
          .from('governance-docs')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mimeType),
          );
    } catch (e) {
      debugPrint('Governance: upload: $e');
      return '$e';
    }
    final err = await _run(
      () => _supabase.from('governance_documents').insert({
        'choir_id': choirId,
        'title': title.trim(),
        'category': category,
        'description': description.trim(),
        'file_path': path,
        'file_name': fileName,
        'mime_type': mimeType,
        'version': (supersedes?.version ?? 0) + 1,
        'supersedes_id': supersedes?.id,
        'committee_id': committeeId,
        'meeting_id': meetingId,
        'access': access,
        'uploaded_by': uploadedBy,
      }),
      'record the document',
    );
    if (err != null) {
      // Do not leave a file nobody can reach.
      try {
        await _supabase.storage.from('governance-docs').remove([path]);
      } catch (_) {}
      return err;
    }
    if (supersedes != null) await archiveDocument(supersedes.id);
    return null;
  }

  Future<String?> archiveDocument(String id) => _run(
    () => _supabase
        .from('governance_documents')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id),
    'archive the document',
  );

  /// A short-lived link to read a private document; null if not allowed.
  Future<String?> signedUrl(String path) async {
    try {
      return await _supabase.storage
          .from('governance-docs')
          .createSignedUrl(path, 300);
    } catch (e) {
      debugPrint('Governance: signed url: $e');
      return null;
    }
  }

  // ------------------------------------------------------------ elections

  Future<List<GovElection>> elections(String choirId) async {
    try {
      final rows = await _supabase
          .from('governance_elections')
          .select()
          .eq('choir_id', choirId)
          .order('held_on', ascending: false);
      return rows.map<GovElection>(GovElection.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: elections: $e');
      return [];
    }
  }

  Future<String?> saveElection({
    String? id,
    required String choirId,
    required String kind,
    required String title,
    required String body,
    required DateTime heldOn,
    String? committeeId,
    String outcome = '',
    String notes = '',
    String? createdBy,
  }) => _run(() async {
    final row = {
      'kind': kind,
      'title': title.trim(),
      'body': body,
      'committee_id': body == 'committee' ? committeeId : null,
      'held_on': _day(heldOn),
      'outcome': outcome.trim(),
      'notes': notes.trim(),
    };
    if (id == null) {
      await _supabase.from('governance_elections').insert({
        ...row,
        'choir_id': choirId,
        'created_by': createdBy,
      });
    } else {
      await _supabase.from('governance_elections').update(row).eq('id', id);
    }
  }, 'save the record');

  Future<List<GovNomination>> nominations(String electionId) async {
    try {
      final rows = await _supabase
          .from('governance_nominations')
          .select()
          .eq('election_id', electionId);
      return rows.map<GovNomination>(GovNomination.fromJson).toList();
    } catch (e) {
      debugPrint('Governance: nominations: $e');
      return [];
    }
  }

  Future<String?> addNomination({
    required String electionId,
    required String memberId,
    required String positionId,
  }) => _run(
    () => _supabase.from('governance_nominations').insert({
      'election_id': electionId,
      'member_id': memberId,
      'position_id': positionId,
    }),
    'add the nomination',
  );

  Future<String?> setNomination(String id, String outcome, {int? votes}) =>
      _run(
        () => _supabase
            .from('governance_nominations')
            .update({'outcome': outcome, 'votes': votes})
            .eq('id', id),
        'update the nomination',
      );
}
