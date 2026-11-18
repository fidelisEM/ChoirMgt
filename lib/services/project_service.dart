import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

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
    'status': p.status.value,
    'manual_progress': p.manualProgress,
    'is_public': p.isPublic,
    'final_report': p.finalReport,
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
  }) async {
    try {
      await _supabase.from('project_tasks').insert({
        'project_id': projectId,
        'title': title.trim(),
        'assignee_id': assigneeId,
        'due_on': dueOn?.toIso8601String().split('T').first,
      });
      return true;
    } catch (e) {
      debugPrint('Could not add the task: $e');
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

  Future<bool> addExpense({
    required String projectId,
    required String description,
    required double amount,
    required String recordedBy,
  }) async {
    try {
      await _supabase.from('project_expenses').insert({
        'project_id': projectId,
        'description': description.trim(),
        'amount': amount,
        'recorded_by': recordedBy,
      });
      return true;
    } catch (e) {
      debugPrint('Could not record the expense: $e');
      return false;
    }
  }

  Future<bool> deleteExpense(String id) async {
    try {
      final rows = await _supabase
          .from('project_expenses')
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the expense: $e');
      return false;
    }
  }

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
}
