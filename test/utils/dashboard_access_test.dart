import 'package:choir_management_system/models/activity_model.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/choir_permissions.dart';
import 'package:choir_management_system/utils/dashboard_access.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a person with [role] (and [position], and any [extra] roles) may see
/// and do on the dashboard, from the app's own permission table.
({ChoirAccess access, List<DashAction> actions}) forMember(
  MemberRole role, {
  String? position,
  List<MemberRole> extra = const [],
}) {
  final p = ChoirPermissions.forMember(
    role: role,
    extraRoles: extra,
    position: position,
  );
  return (access: ChoirAccess.from(p), actions: dashActionsFor(p));
}

void main() {
  group('what each role sees', () {
    test('Super Admin and choir Admin see everything', () {
      // A global admin may do everything in every choir; the choir Admin has
      // the full table in their own.
      final all = ChoirPermission.values.toSet();
      final access = ChoirAccess.from(all);
      expect([
        access.members,
        access.requests,
        access.attendance,
        access.finance,
        access.events,
      ], everyElement(isTrue));
      final admin = forMember(MemberRole.admin);
      expect(admin.access.finance, isTrue);
      expect(admin.access.members, isTrue);
      expect(dashActionsFor(all), DashAction.values);
    });

    test('Chairperson sees membership, requests, attendance, not money', () {
      final r = forMember(MemberRole.leader, position: 'Chairperson');
      expect(r.access.members, isTrue);
      expect(r.access.requests, isTrue);
      expect(r.access.attendance, isTrue);
      expect(r.access.events, isTrue);
      expect(r.access.finance, isFalse);
      expect(r.actions, isNot(contains(DashAction.recordPayment)));
      expect(r.actions, contains(DashAction.approveJoinRequests));
      expect(r.actions, contains(DashAction.createEvent));
      expect(r.actions, contains(DashAction.viewReports));
    });

    test('Secretary sees the same records as the Chairperson', () {
      final chair = forMember(MemberRole.leader, position: 'chairperson');
      final secretary = forMember(MemberRole.leader, position: 'Secretary');
      expect(secretary.actions, chair.actions);
      expect(secretary.access.finance, isFalse);
      expect(secretary.access.members, isTrue);
    });

    test('Treasurer sees money and events, not members or attendance', () {
      final r = forMember(MemberRole.leader, position: 'Treasurer');
      expect(r.access.finance, isTrue);
      expect(r.access.events, isTrue);
      expect(r.access.members, isFalse);
      expect(r.access.requests, isFalse);
      expect(r.access.attendance, isFalse);
      expect(r.actions, contains(DashAction.recordPayment));
      expect(r.actions, contains(DashAction.viewReports));
      expect(r.actions, isNot(contains(DashAction.registerMember)));
      expect(r.actions, isNot(contains(DashAction.approveJoinRequests)));
      expect(r.actions, isNot(contains(DashAction.takeAttendance)));
    });

    test('an ordinary member sees none of the staff figures or actions', () {
      final r = forMember(MemberRole.choir);
      expect(r.access.any, isFalse);
      expect(r.actions, isEmpty);
    });

    test('a leader with no recognised position has no staff rights', () {
      final r = forMember(MemberRole.leader, position: 'Mascot');
      expect(r.access.any, isFalse);
      expect(r.actions, isEmpty);
    });
  });

  group('a person with several roles', () {
    test('gets what all of them allow, and nothing more', () {
      // Treasurer who also sits on the committee.
      final r = forMember(
        MemberRole.leader,
        position: 'Treasurer',
        extra: [MemberRole.committee],
      );
      expect(r.access.finance, isTrue);
      expect(r.actions, contains(DashAction.recordPayment));
      expect(r.actions, contains(DashAction.createEvent)); // from committee
      expect(r.access.members, isFalse); // neither role may
      expect(r.actions, isNot(contains(DashAction.registerMember)));
    });

    test('an ordinary member who is also the Treasurer sees the money', () {
      final r = forMember(
        MemberRole.choir,
        extra: [MemberRole.leader],
        position: 'Treasurer',
      );
      expect(r.access.finance, isTrue);
      expect(r.access.attendance, isFalse);
    });

    test('rights in one choir do not open another', () {
      final here = ChoirAccess.from(
        ChoirPermissions.forMember(
          role: MemberRole.leader,
          position: 'treasurer',
        ),
      );
      final there = ChoirAccess.from(
        ChoirPermissions.forMember(role: MemberRole.choir),
      );
      expect(here.finance, isTrue);
      expect(there.finance, isFalse);
      expect(there.any, isFalse);
    });
  });

  group('recent activity respects the role', () {
    test('the Treasurer sees payments but not who joined', () {
      final a = forMember(MemberRole.leader, position: 'treasurer').access;
      expect(a.allows(ActivityType.paymentReceived), isTrue);
      expect(a.allows(ActivityType.memberJoined), isFalse);
      expect(a.allows(ActivityType.joinApproved), isFalse);
      expect(a.allows(ActivityType.attendanceRecorded), isFalse);
    });

    test('the Secretary sees who joined but not payments', () {
      final a = forMember(MemberRole.leader, position: 'secretary').access;
      expect(a.allows(ActivityType.memberJoined), isTrue);
      expect(a.allows(ActivityType.joinApproved), isTrue);
      expect(a.allows(ActivityType.attendanceRecorded), isTrue);
      expect(a.allows(ActivityType.paymentReceived), isFalse);
      expect(a.allows(ActivityType.songAdded), isTrue);
    });

    test('someone with no staff right sees no activity at all', () {
      final a = forMember(MemberRole.choir).access;
      for (final type in ActivityType.values) {
        expect(a.allows(type), isFalse, reason: '$type');
      }
    });
  });
}
