import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/choir_permissions.dart';
import 'package:choir_management_system/utils/member_role_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('roleDetailsMetadata', () {
    test('a Leader as the main role keeps the position', () {
      expect(
        roleDetailsMetadata(mainRole: MemberRole.leader, position: 'Secretary'),
        {'position': 'Secretary'},
      );
    });

    test('an Admin who is also a Leader through an extra role keeps it', () {
      expect(
        roleDetailsMetadata(
          mainRole: MemberRole.admin,
          extraRoles: [MemberRole.leader],
          position: 'Secretary',
        ),
        {'position': 'Secretary'},
      );
    });

    test('a position means nothing without a Leader or trainer role', () {
      expect(
        roleDetailsMetadata(mainRole: MemberRole.admin, position: 'Secretary'),
        isEmpty,
      );
    });

    test('a committee name is kept for a committee role in either place', () {
      expect(
        roleDetailsMetadata(mainRole: MemberRole.committee, committee: 'Music'),
        {'committee': 'Music'},
      );
      expect(
        roleDetailsMetadata(
          mainRole: MemberRole.leader,
          extraRoles: [MemberRole.committee],
          position: 'Treasurer',
          committee: 'Welfare',
        ),
        {'position': 'Treasurer', 'committee': 'Welfare'},
      );
    });

    test('empty entries are left out', () {
      expect(
        roleDetailsMetadata(
          mainRole: MemberRole.leader,
          position: '',
          committee: '',
        ),
        isEmpty,
      );
    });
  });

  group('a Secretary who is also the Admin', () {
    test('has the rights of both, whichever role is the main one', () {
      final leaderFirst = ChoirPermissions.forMember(
        role: MemberRole.leader,
        extraRoles: [MemberRole.admin],
        position: 'Secretary',
      );
      final adminFirst = ChoirPermissions.forMember(
        role: MemberRole.admin,
        extraRoles: [MemberRole.leader],
        position: 'Secretary',
      );
      expect(adminFirst, leaderFirst);
      expect(adminFirst, contains(ChoirPermission.approveJoinRequests));
      expect(adminFirst, contains(ChoirPermission.assignRoles));
    });

    test('a Leader extra role without a position adds nothing', () {
      final without = ChoirPermissions.forMember(
        role: MemberRole.choir,
        extraRoles: [MemberRole.leader],
      );
      expect(without, isEmpty);
    });
  });
}
