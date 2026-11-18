import 'package:choir_management_system/controllers/my_choir_permissions.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/choir_permissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Set<ChoirPermission> leader(String position) =>
      ChoirPermissions.forRole(MemberRole.leader, position: position);

  group('ChoirPermissions.forRole', () {
    test('chairperson and secretary run members, requests and attendance', () {
      for (final position in [
        'Chairperson',
        'Vice-Chairperson',
        'Secretary',
        'Vice-Secretary',
        'Assistant Secretary',
        'Organizing Secretary',
      ]) {
        expect(leader(position), {
          ChoirPermission.approveJoinRequests,
          ChoirPermission.manageMembers,
          ChoirPermission.takeAttendance,
          ChoirPermission.sendMessages,
          ChoirPermission.viewReports,
          ChoirPermission.manageEvents,
          ChoirPermission.manageProjects,
          ChoirPermission.manageGovernance,
        }, reason: position);
      }
    });

    test('the treasurer and the assistant treasurer handle payments', () {
      for (final position in ['Treasurer', 'Assistant Treasurer']) {
        expect(leader(position), {
          ChoirPermission.managePayments,
          ChoirPermission.sendMessages,
          ChoirPermission.viewReports,
          ChoirPermission.overseeProjects,
        });
      }
    });

    test('the music director approves requests and takes attendance', () {
      expect(leader('Music Director'), {
        ChoirPermission.approveJoinRequests,
        ChoirPermission.takeAttendance,
        ChoirPermission.sendMessages,
        ChoirPermission.manageRehearsals,
      });
    });

    test('a leader with no recognised position has no rights', () {
      expect(leader('Other'), isEmpty);
      expect(ChoirPermissions.forRole(MemberRole.leader), isEmpty);
    });

    test('patron, trainer, committee and board', () {
      expect(ChoirPermissions.forRole(MemberRole.patron), {
        ChoirPermission.approveJoinRequests,
        ChoirPermission.sendMessages,
        ChoirPermission.viewReports,
      });
      expect(ChoirPermissions.forRole(MemberRole.trainer), {
        ChoirPermission.takeAttendance,
      });
      expect(ChoirPermissions.forRole(MemberRole.committee), {
        ChoirPermission.sendMessages,
        ChoirPermission.viewReports,
        ChoirPermission.manageCommitteeEvents,
        ChoirPermission.manageProjects,
      });
      expect(ChoirPermissions.forRole(MemberRole.board), {
        ChoirPermission.viewReports,
        ChoirPermission.overseeProjects,
        ChoirPermission.manageGovernance,
        ChoirPermission.voteResolutions,
      });
    });

    test('only the board and the choir admin vote on resolutions', () {
      for (final role in MemberRole.values) {
        final votes = ChoirPermissions.forRole(
          role,
          position: 'Chairperson',
        ).contains(ChoirPermission.voteResolutions);
        expect(
          votes,
          role == MemberRole.board || role == MemberRole.admin,
          reason: role.name,
        );
      }
    });

    test('the committee never reads the board records', () {
      expect(
        ChoirPermissions.forRole(MemberRole.committee),
        isNot(contains(ChoirPermission.manageGovernance)),
      );
    });

    test('an ordinary member has none', () {
      expect(ChoirPermissions.forRole(MemberRole.choir), isEmpty);
    });

    test('the choir admin has everything, including assigning roles', () {
      expect(
        ChoirPermissions.forRole(MemberRole.admin),
        ChoirPermission.values.toSet(),
      );
    });

    test('only the choir admin assigns roles', () {
      for (final role in MemberRole.values.where(
        (r) => r != MemberRole.admin,
      )) {
        expect(
          ChoirPermissions.forRole(role, position: 'Chairperson'),
          isNot(contains(ChoirPermission.assignRoles)),
          reason: role.name,
        );
      }
    });
  });

  group('ChoirPermissions.forMember', () {
    test('extra roles add their rights to the main role', () {
      final rights = ChoirPermissions.forMember(
        role: MemberRole.leader,
        position: 'Treasurer',
        extraRoles: [MemberRole.patron],
      );
      expect(rights, contains(ChoirPermission.managePayments));
      expect(rights, contains(ChoirPermission.approveJoinRequests));
    });

    test('reads a choir_members row', () {
      expect(
        ChoirPermissions.forRow({
          'role': 'leader',
          'metadata': {
            'position': 'Secretary',
            'extra_roles': ['trainer'],
          },
        }),
        contains(ChoirPermission.manageMembers),
      );
      expect(ChoirPermissions.forRow({'role': 'unknown'}), isEmpty);
    });
  });

  group('MyChoirPermissions', () {
    UserModel user(UserRole role) => UserModel(
      id: 'u1',
      email: 'u@x.com',
      fullName: 'U',
      phoneNumber: '',
      role: role,
      createdAt: DateTime(2026),
    );

    ChoirModel choir(
      String id, {
      String adminId = 'a',
      String leaderId = 'l',
    }) => ChoirModel(
      id: id,
      name: id,
      description: '',
      leaderId: leaderId,
      adminId: adminId,
      createdAt: DateTime(2026),
    );

    test('rights are per choir', () async {
      final perms = MyChoirPermissions(
        fetchMemberships: (_) async => [
          {
            'choir_id': 'c1',
            'role': 'leader',
            'metadata': {'position': 'Treasurer'},
          },
        ],
      );
      await perms.load(user(UserRole.choirMember), [choir('c1'), choir('c2')]);

      expect(perms.can(ChoirPermission.managePayments, 'c1'), isTrue);
      expect(perms.can(ChoirPermission.managePayments, 'c2'), isFalse);
      expect(perms.can(ChoirPermission.manageMembers, 'c1'), isFalse);
      expect(perms.canAnywhere(ChoirPermission.managePayments), isTrue);
    });

    test('the choir admin has every right in their own choir', () async {
      final perms = MyChoirPermissions(fetchMemberships: (_) async => []);
      await perms.load(user(UserRole.choirMember), [
        choir('c1', adminId: 'u1'),
      ]);

      expect(perms.can(ChoirPermission.assignRoles, 'c1'), isTrue);
      expect(perms.can(ChoirPermission.assignRoles, 'c2'), isFalse);
    });

    test('a global admin can do everything everywhere', () async {
      final perms = MyChoirPermissions(fetchMemberships: (_) async => []);
      await perms.load(user(UserRole.admin), const []);

      expect(perms.can(ChoirPermission.managePayments, 'anything'), isTrue);
      expect(perms.can(ChoirPermission.managePayments, null), isTrue);
    });

    test('an ordinary member can do nothing', () async {
      final perms = MyChoirPermissions(
        fetchMemberships: (_) async => [
          {'choir_id': 'c1', 'role': 'choir', 'metadata': <String, dynamic>{}},
        ],
      );
      await perms.load(user(UserRole.choirMember), [choir('c1')]);

      expect(perms.hasAnyStaffRight, isFalse);
      expect(perms.can(ChoirPermission.viewReports, 'c1'), isFalse);
    });

    test('a failed lookup leaves only what the choir columns grant', () async {
      final perms = MyChoirPermissions(
        fetchMemberships: (_) async => throw Exception('offline'),
      );
      await perms.load(user(UserRole.choirMember), [
        choir('c1', leaderId: 'u1'),
      ]);

      expect(perms.can(ChoirPermission.manageMembers, 'c1'), isTrue);
    });
  });
}
