import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../utils/project_directory.dart';

/// Projects, their tasks, spending and volunteers. Who may read or change
/// what is decided by the database (migration 027).
class ProjectService {
  SupabaseClient get _supabase => Supabase.instance.client;

  /// Leaders read the full rows, budget included. Members get the public
  /// projects without any money.
  Future<List<ProjectModel>> projects(
    String choirId, {
    required bool leader,
  }) async {
    try {
      final rows = leader
          ? await _supabase
                .from('projects')
                .select()
                .eq('choir_id', choirId)
                .order('starts_on', ascending: true, nullsFirst: false)
          : await _supabase.rpc(
              'choir_projects_for_members',
              params: {'p_choir': choirId},
            );
      return (rows as List)
          .map<ProjectModel>(
            (r) => ProjectModel.fromJson(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
    } catch (e) {
      debugPrint('Could not load projects: $e');
      return [];
    }
  }

  Map<String, dynamic> _row(ProjectModel p) => {
    'choir_id': p.choirId,
    'title': p.title.trim(),
    'objective': p.objective.trim(),
    'expected_results': p.expectedResults.trim(),
    'area': p.area,
    'responsible_id': p.responsibleId,
    'budget': p.budget ?? 0,
    'currency': p.currency,
    'starts_on': p.startsOn?.toIso8601String().split('T').first,
    'ends_on': p.endsOn?.toIso8601String().split('T').first,
    'manual_progress': p.manualProgress.clamp(0, 99),
    'priority': p.priority,
    'location': p.location.trim().isEmpty ? null : p.location.trim(),
    'fundraising_target': p.fundraisingTarget,
    'is_public': p.isPublic,
  };

  Future<bool> create(ProjectModel project, {required String createdBy}) async {
    try {
      await _supabase.from('projects').insert({
        ..._row(project),
        'created_by': createdBy,
      });
      return true;
    } catch (e) {
      debugPrint('Could not create the project: $e');
      return false;
    }
  }

  Future<bool> update(ProjectModel project) async {
    try {
      final rows = await _supabase
          .from('projects')
          .update(_row(project))
          .eq('id', project.id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not update the project: $e');
      return false;
    }
  }

  Future<bool> delete(String projectId) async {
    try {
      final rows = await _supabase
          .from('projects')
          .delete()
          .eq('id', projectId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the project: $e');
      return false;
    }
  }

  Future<List<ProjectTask>> tasks(String projectId) async {
    try {
      final rows = await _supabase
          .from('project_tasks')
          .select()
          .eq('project_id', projectId)
          .order('created_at');
      return rows.map<ProjectTask>(ProjectTask.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load tasks: $e');
      return [];
    }
  }

  /// Every task of the choir's projects, for the dashboard totals.
  Future<List<ProjectTask>> tasksForProjects(List<String> projectIds) async {
    if (projectIds.isEmpty) return [];
    try {
      final rows = await _supabase
          .from('project_tasks')
          .select()
          .inFilter('project_id', projectIds);
      return rows.map<ProjectTask>(ProjectTask.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load tasks: $e');
      return [];
    }
  }

  Future<bool> addTask({
    required String projectId,
    required String title,
    String? assigneeId,
    DateTime? dueOn,
    DateTime? startOn,
    String? description,
    String priority = 'normal',
  }) async {
    try {
      await _supabase.from('project_tasks').insert({
        'project_id': projectId,
        'title': title.trim(),
        'assignee_id': assigneeId,
        'due_on': dueOn?.toIso8601String().split('T').first,
        'start_on': startOn?.toIso8601String().split('T').first,
        'description': _blank(description),
        'priority': priority,
      });
      return true;
    } catch (e) {
      debugPrint('Could not add the task: $e');
      return false;
    }
  }

  /// Sets a task's status (not_started, in_progress, completed, blocked or
  /// cancelled) and, optionally, a progress note.
  Future<bool> setTaskStatus(
    String taskId,
    String status, {
    String? notes,
  }) async {
    try {
      final rows = await _supabase
          .from('project_tasks')
          .update({'status': status, if (notes != null) 'notes': _blank(notes)})
          .eq('id', taskId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not update the task: $e');
      return false;
    }
  }

  Future<bool> setTaskDone(String taskId, bool done) async {
    try {
      final rows = await _supabase
          .from('project_tasks')
          .update({
            'done': done,
            'done_at': done ? DateTime.now().toUtc().toIso8601String() : null,
          })
          .eq('id', taskId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not update the task: $e');
      return false;
    }
  }

  Future<bool> deleteTask(String taskId) async {
    try {
      final rows = await _supabase
          .from('project_tasks')
          .delete()
          .eq('id', taskId)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the task: $e');
      return false;
    }
  }

  Future<List<ProjectExpense>> expenses(String projectId) async {
    try {
      final rows = await _supabase
          .from('project_expenses')
          .select()
          .eq('project_id', projectId)
          .order('spent_on', ascending: false);
      return rows.map<ProjectExpense>(ProjectExpense.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load expenses: $e');
      return [];
    }
  }

  /// Records spending in the project's own currency. Returns null on
  /// success, otherwise the reason to show (for example a repeated reference).
  Future<String?> addExpense({
    required String projectId,
    required String description,
    required double amount,
    required String recordedBy,
    String? category,
    String? paidTo,
    String? paymentMethod,
    String? reference,
    DateTime? spentOn,
  }) => _write(
    () => _supabase.from('project_expenses').insert({
      'project_id': projectId,
      'description': description.trim(),
      'amount': amount,
      'recorded_by': recordedBy,
      'category': _blank(category),
      'paid_to': _blank(paidTo),
      'payment_method': _blank(paymentMethod),
      'reference': _blank(reference),
      if (spentOn != null) 'spent_on': _day(spentOn),
    }),
    'record the expense',
  );

  /// A mistake is voided with a reason, never deleted: it stays on record.
  Future<String?> voidExpense(String id, String reason) => _write(
    () => _supabase
        .from('project_expenses')
        .update({
          'voided_at': DateTime.now().toUtc().toIso8601String(),
          'void_reason': reason.trim(),
        })
        .eq('id', id),
    'void the expense',
  );

  Future<List<ProjectFunding>> funding(String projectId) async {
    try {
      final rows = await _supabase
          .from('project_funding')
          .select()
          .eq('project_id', projectId)
          .order('received_on', ascending: false);
      return rows.map<ProjectFunding>(ProjectFunding.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load funding: $e');
      return [];
    }
  }

  /// Records funds received, in the project's own currency (the database sets
  /// it). Returns null on success, otherwise the reason to show.
  Future<String?> addFunding({
    required String projectId,
    required double amount,
    required String recordedBy,
    String source = '',
    String? contributor,
    String? reference,
    String? notes,
    DateTime? receivedOn,
  }) => _write(
    () => _supabase.from('project_funding').insert({
      'project_id': projectId,
      'amount': amount,
      'currency': '-',
      'source': source.trim(),
      'contributor': _blank(contributor),
      'reference': _blank(reference),
      'notes': _blank(notes),
      'recorded_by': recordedBy,
      if (receivedOn != null) 'received_on': _day(receivedOn),
    }),
    'record the funds',
  );

  Future<String?> voidFunding(String id, String reason) => _write(
    () => _supabase
        .from('project_funding')
        .update({
          'voided_at': DateTime.now().toUtc().toIso8601String(),
          'void_reason': reason.trim(),
        })
        .eq('id', id),
    'void the funds',
  );

  /// Whether the signed-in member has volunteered for the project.
  Future<bool> isVolunteer(String projectId, String userId) async {
    try {
      final row = await _supabase
          .from('project_volunteers')
          .select('user_id')
          .eq('project_id', projectId)
          .eq('user_id', userId)
          .maybeSingle();
      return row != null;
    } catch (e) {
      return false;
    }
  }

  Future<bool> setVolunteer(String projectId, String userId, bool join) async {
    try {
      if (join) {
        await _supabase.from('project_volunteers').upsert({
          'project_id': projectId,
          'user_id': userId,
        });
      } else {
        await _supabase
            .from('project_volunteers')
            .delete()
            .eq('project_id', projectId)
            .eq('user_id', userId);
      }
      return true;
    } catch (e) {
      debugPrint('Could not change the volunteer sign-up: $e');
      return false;
    }
  }

  /// Names of everyone who volunteered, for the people who run the project.
  Future<List<Map<String, dynamic>>> volunteers(String projectId) async {
    try {
      final rows = await _supabase
          .from('project_volunteers')
          .select(
            'user_id, users!project_volunteers_user_id_fkey(full_name,email)',
          )
          .eq('project_id', projectId);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Could not load volunteers: $e');
      return [];
    }
  }

  // ------------------------------------------------------------ directory

  static String _day(DateTime d) => d.toIso8601String().split('T').first;
  static String? _blank(String? v) =>
      v == null || v.trim().isEmpty ? null : v.trim();
  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<String?> _write(Future<dynamic> Function() run, String what) async {
    try {
      await run();
      return null;
    } on PostgrestException catch (e) {
      debugPrint('Could not $what: ${e.message}');
      return e.message;
    } catch (e) {
      debugPrint('Could not $what: $e');
      return '$e';
    }
  }

  /// The choir's project counts, and the money by currency for people who may
  /// see it; null when they cannot be read.
  Future<ProjectSummary?> summary(String choirId) async {
    try {
      final r = await _supabase.rpc(
        'projects_summary',
        params: {'p_choir': choirId},
      );
      return ProjectSummary.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Projects: summary: $e');
      return null;
    }
  }

  /// One page of projects that match [query]. Throws if the person may not
  /// see this choir's projects, or the read fails.
  Future<ProjectPage> page(String choirId, ProjectQuery query) async {
    final r = await _supabase.rpc(
      'projects_page',
      params: {
        'p_choir': choirId,
        'p_status': query.status,
        'p_area': query.area,
        'p_coordinator': query.coordinatorId,
        'p_currency': query.currency,
        'p_from': query.from == null ? null : _iso(query.from!),
        'p_to': query.to == null ? null : _iso(query.to!),
        'p_query': query.text.trim().isEmpty ? null : query.text.trim(),
        'p_attention': query.attention,
        'p_sort': query.sort.value,
        'p_desc': query.descending,
        'p_limit': query.pageSize,
        'p_offset': query.page * query.pageSize,
      },
    );
    return ProjectPage.fromJson(Map<String, dynamic>.from(r as Map));
  }

  /// Every project that matches [query], all pages, for an export.
  Future<List<ProjectModel>> all(String choirId, ProjectQuery query) async {
    final out = <ProjectModel>[];
    for (var p = 0; ; p++) {
      final next = await page(choirId, query.copyWith(page: p, pageSize: 200));
      out.addAll(next.rows);
      if (out.length >= next.total || next.rows.isEmpty) return out;
    }
  }

  // ------------------------------------------------------------- workflow
  // Each step is checked in the database. They return null on success,
  // otherwise the reason to show.

  Future<String?> submit(String projectId) => _write(
    () => _supabase.rpc('submit_project', params: {'p_project': projectId}),
    'submit the project',
  );

  Future<String?> review(String projectId) => _write(
    () => _supabase.rpc('review_project', params: {'p_project': projectId}),
    'review the project',
  );

  Future<String?> decide(String projectId, bool approve, {String? note}) =>
      _write(
        () => _supabase.rpc(
          'decide_project',
          params: {
            'p_project': projectId,
            'p_approve': approve,
            'p_note': note,
          },
        ),
        'decide on the project',
      );

  Future<String?> start(String projectId) => _write(
    () => _supabase.rpc('start_project', params: {'p_project': projectId}),
    'start the project',
  );

  Future<String?> hold(String projectId, bool hold) => _write(
    () => _supabase.rpc(
      'hold_project',
      params: {'p_project': projectId, 'p_hold': hold},
    ),
    'pause or resume the project',
  );

  Future<String?> cancel(String projectId, String reason) => _write(
    () => _supabase.rpc(
      'cancel_project',
      params: {'p_project': projectId, 'p_reason': reason},
    ),
    'cancel the project',
  );

  Future<String?> close(String projectId, String report) => _write(
    () => _supabase.rpc(
      'close_project',
      params: {'p_project': projectId, 'p_report': report},
    ),
    'complete the project',
  );

  // ---------------------------------------------------------- milestones

  Future<List<ProjectMilestone>> milestones(String projectId) async {
    try {
      final rows = await _supabase
          .from('project_milestones')
          .select()
          .eq('project_id', projectId)
          .order('target_on', ascending: true, nullsFirst: false)
          .order('created_at');
      return rows.map<ProjectMilestone>(ProjectMilestone.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load milestones: $e');
      return [];
    }
  }

  Future<bool> addMilestone({
    required String projectId,
    required String title,
    String? description,
    DateTime? targetOn,
    String? responsibleId,
  }) async {
    try {
      await _supabase.from('project_milestones').insert({
        'project_id': projectId,
        'title': title.trim(),
        'description': _blank(description),
        'target_on': targetOn == null ? null : _day(targetOn),
        'responsible_id': responsibleId,
      });
      return true;
    } catch (e) {
      debugPrint('Could not add the milestone: $e');
      return false;
    }
  }

  Future<bool> setMilestoneAchieved(String id, bool achieved) async {
    try {
      final rows = await _supabase
          .from('project_milestones')
          .update({'achieved': achieved})
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not update the milestone: $e');
      return false;
    }
  }

  // ------------------------------------------------------------- updates

  Future<List<ProjectUpdate>> updates(String projectId) async {
    try {
      final rows = await _supabase
          .from('project_updates')
          .select('*, users!project_updates_created_by_fkey(full_name)')
          .eq('project_id', projectId)
          .order('created_at', ascending: false)
          .limit(50);
      return [
        for (final r in rows)
          ProjectUpdate.fromJson({
            ...r,
            'author': (r['users'] as Map?)?['full_name'],
          }),
      ];
    } catch (e) {
      debugPrint('Could not load updates: $e');
      return [];
    }
  }

  Future<String?> postUpdate({
    required String projectId,
    required String title,
    required String createdBy,
    String body = '',
    String? progressSummary,
    String? challenges,
    String? nextSteps,
  }) => _write(
    () => _supabase.from('project_updates').insert({
      'project_id': projectId,
      'title': title.trim(),
      'body': body.trim(),
      'progress_summary': _blank(progressSummary),
      'challenges': _blank(challenges),
      'next_steps': _blank(nextSteps),
      'created_by': createdBy,
    }),
    'post the update',
  );

  // ------------------------------------------------------------- history

  /// What was changed about a project, newest first, with who changed it.
  /// Empty for someone who may not see it, or when it cannot be read.
  Future<List<ProjectChange>> history(
    String projectId, {
    int limit = 60,
  }) async {
    try {
      final rows = await _supabase
          .from('project_audit')
          .select('field, old_value, new_value, note, changed_at, changed_by')
          .eq('project_id', projectId)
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
          ProjectChange(
            field: '${r['field']}',
            at:
                DateTime.tryParse('${r['changed_at']}')?.toLocal() ??
                DateTime.now(),
            oldValue: r['old_value'] as String?,
            newValue: r['new_value'] as String?,
            note: r['note'] as String?,
            by: names['${r['changed_by']}'],
          ),
      ];
    } catch (e) {
      debugPrint('Projects: history: $e');
      return const [];
    }
  }
}
