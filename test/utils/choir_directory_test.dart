import 'package:choir_management_system/models/choir_model.dart';
import 'package:choir_management_system/utils/choir_directory.dart';
import 'package:flutter_test/flutter_test.dart';

ChoirModel choir({bool active = true}) => ChoirModel(
  id: 'c1',
  name: 'Kwaya',
  description: '',
  leaderId: '',
  adminId: '',
  createdAt: DateTime(2026),
  isActive: active,
);

void main() {
  group('how a person stands with a choir', () {
    ChoirRelation rel({
      bool member = false,
      bool manager = false,
      bool pending = false,
      bool active = true,
    }) => relationOf(
      choir: choir(active: active),
      isMember: member,
      isManager: manager,
      hasPending: pending,
    );

    test('one relation applies, in this order of strength', () {
      expect(
        rel(manager: true, member: true, pending: true),
        ChoirRelation.manager,
      );
      expect(rel(member: true, pending: true), ChoirRelation.member);
      expect(rel(pending: true), ChoirRelation.pending);
      expect(rel(), ChoirRelation.available);
      expect(rel(active: false), ChoirRelation.closed);
    });

    test('a member of a switched-off choir is still a member', () {
      expect(rel(member: true, active: false), ChoirRelation.member);
    });
  });

  group('actions never conflict', () {
    test('a member is never asked to join', () {
      for (final r in [ChoirRelation.member, ChoirRelation.manager]) {
        final a = actionsFor(r, canApproveRequests: true);
        expect(a, isNot(contains(ChoirAction.requestToJoin)));
        expect(a, isNot(contains(ChoirAction.cancelRequest)));
        expect(a, contains(ChoirAction.openDashboard));
      }
    });

    test('someone waiting can cancel but not ask again', () {
      final a = actionsFor(ChoirRelation.pending);
      expect(a, contains(ChoirAction.cancelRequest));
      expect(a, isNot(contains(ChoirAction.requestToJoin)));
    });

    test('someone outside can ask, and cannot manage', () {
      final a = actionsFor(ChoirRelation.available);
      expect(a, [ChoirAction.viewDetails, ChoirAction.requestToJoin]);
      expect(a, isNot(contains(ChoirAction.manage)));
      expect(a, isNot(contains(ChoirAction.manageRequests)));
    });

    test('a closed choir offers details only', () {
      expect(actionsFor(ChoirRelation.closed), [ChoirAction.viewDetails]);
    });

    test('answering requests is only for those who may', () {
      expect(
        actionsFor(ChoirRelation.manager),
        isNot(contains(ChoirAction.manageRequests)),
      );
      expect(
        actionsFor(ChoirRelation.manager, canApproveRequests: true),
        contains(ChoirAction.manageRequests),
      );
    });

    test('the member count is for people in the choir only', () {
      expect(mayShowMemberCount(ChoirRelation.member), isTrue);
      expect(mayShowMemberCount(ChoirRelation.manager), isTrue);
      expect(mayShowMemberCount(ChoirRelation.available), isFalse);
      expect(mayShowMemberCount(ChoirRelation.pending), isFalse);
    });
  });

  group('the search filter', () {
    test('an empty search is no filter', () {
      expect(choirSearchFilter('   '), isNull);
      expect(choirSearchFilter('%*()'), isNull);
    });

    test('looks in name, acronym, parish, diocese and place', () {
      final f = choirSearchFilter('Gaspar')!;
      for (final column in [
        'name',
        'acronym',
        'parish',
        'diocese',
        'location',
        'decania',
      ]) {
        expect(f, contains('$column.ilike.*Gaspar*'));
      }
    });

    test('a code finds the choir by acronym and number', () {
      final f = choirSearchFilter('ktb-001')!;
      expect(f, contains('and(acronym.ilike.ktb,choir_number.eq.1)'));
    });

    test('characters that would break the filter are removed', () {
      final f = choirSearchFilter('St. Peter, (Cathedral) "x"')!;
      expect(f, isNot(contains('"')));
      expect(f.split(',').every((p) => p.contains('.')), isTrue);
      expect(f, contains('name.ilike.*St. Peter   Cathedral   x*'));
    });
  });
}
