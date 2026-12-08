import '../models/models.dart';
import 'member_role_labels.dart';

/// Things a person can be allowed to do inside a choir.
enum ChoirPermission {
  approveJoinRequests,
  manageMembers,
  managePayments,
  takeAttendance,
  sendMessages,
  viewReports,
  assignRoles,

  /// Create, edit, cancel and delete any event.
  manageEvents,

  /// The same, for rehearsals only.
  manageRehearsals,

  /// Create events and manage the ones you created.
  manageCommitteeEvents,

  /// Create and run projects.
  manageProjects,

  /// See every project with its budget and spending, without changing it.
  overseeProjects,

  /// Read and write the board's meetings, resolutions, objectives and risks.
  manageGovernance,

  /// Vote on a resolution.
  voteResolutions,
}

/// What each role and leadership position may do. The same table lives in the
/// database as `public.choir_can` (migration 022); change both together.
class ChoirPermissions {
  const ChoirPermissions._();

  static const _all = {
    ChoirPermission.approveJoinRequests,
    ChoirPermission.manageMembers,
    ChoirPermission.managePayments,
    ChoirPermission.takeAttendance,
    ChoirPermission.sendMessages,
    ChoirPermission.viewReports,
    ChoirPermission.assignRoles,
    ChoirPermission.manageEvents,
    ChoirPermission.manageRehearsals,
    ChoirPermission.manageCommitteeEvents,
    ChoirPermission.manageProjects,
    ChoirPermission.overseeProjects,
    ChoirPermission.manageGovernance,
    ChoirPermission.voteResolutions,
  };

  /// Assistant and vice positions have the rights of the position they help.
  static const _chair = {
    'chairperson',
    'vice-chairperson',
    'assistant chairperson',
    'president',
    'vice-president',
    'assistant president',
  };
  static const _secretary = {
    'secretary',
    'vice-secretary',
    'assistant secretary',
    'organizing secretary',
  };
  static const _treasurer = {'treasurer', 'assistant treasurer'};
  static const _music = {
    'music director',
    'assistant music director',
    'director',
    'assistant director',
  };

  static const _chairAndSecretary = {
    ChoirPermission.approveJoinRequests,
    ChoirPermission.manageMembers,
    ChoirPermission.takeAttendance,
    ChoirPermission.sendMessages,
    ChoirPermission.viewReports,
    ChoirPermission.manageEvents,
    ChoirPermission.manageProjects,
    ChoirPermission.manageGovernance,
  };

  /// Rights of one role, given the member's leadership [position] (only used
  /// for the leader role).
  static Set<ChoirPermission> forRole(MemberRole role, {String? position}) {
    switch (role) {
      case MemberRole.admin:
        return _all; // the choir admin
      case MemberRole.leader:
        final pos = (position ?? '').trim().toLowerCase();
        if (_chair.contains(pos) || _secretary.contains(pos)) {
          return _chairAndSecretary;
        }
        if (_treasurer.contains(pos)) {
          return {
            ChoirPermission.managePayments,
            ChoirPermission.sendMessages,
            ChoirPermission.viewReports,
            ChoirPermission.overseeProjects,
          };
        }
        if (_music.contains(pos)) {
          return {
            ChoirPermission.approveJoinRequests,
            ChoirPermission.takeAttendance,
            ChoirPermission.sendMessages,
            ChoirPermission.manageRehearsals,
          };
        }
        return const {};
      case MemberRole.patron:
        return {
          ChoirPermission.approveJoinRequests,
          ChoirPermission.sendMessages,
          ChoirPermission.viewReports,
        };
      case MemberRole.trainer:
        return {ChoirPermission.takeAttendance};
      case MemberRole.committee:
        return {
          ChoirPermission.sendMessages,
          ChoirPermission.viewReports,
          ChoirPermission.manageCommitteeEvents,
          ChoirPermission.manageProjects,
        };
      case MemberRole.board:
        return {
          ChoirPermission.viewReports,
          ChoirPermission.overseeProjects,
          ChoirPermission.manageGovernance,
          ChoirPermission.voteResolutions,
        };
      case MemberRole.choir:
        return const {};
    }
  }

  /// Everything a member may do: their main role plus any extra roles.
  static Set<ChoirPermission> forMember({
    required MemberRole role,
    List<MemberRole> extraRoles = const [],
    String? position,
  }) => {
    ...forRole(role, position: position),
    for (final extra in extraRoles) ...forRole(extra, position: position),
  };

  /// Rights from one `choir_members` row (`role` and `metadata`).
  static Set<ChoirPermission> forRow(Map<String, dynamic> row) {
    final role = MemberRole.values.firstWhere(
      (r) => r.name == row['role'],
      orElse: () => MemberRole.choir,
    );
    final metadata = row['metadata'];
    return forMember(
      role: role,
      extraRoles: extraRolesFromMetadata(metadata),
      position: metadata is Map ? metadata['position'] as String? : null,
    );
  }
}
