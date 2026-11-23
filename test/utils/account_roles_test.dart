import 'package:choir_management_system/models/user_model.dart';
import 'package:choir_management_system/utils/account_roles.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel user(
  String name,
  UserRole role, {
  String email = '',
  String phone = '',
}) => UserModel(
  id: name,
  email: email.isEmpty ? '${name.toLowerCase()}@x.org' : email,
  fullName: name,
  phoneNumber: phone,
  role: role,
  createdAt: DateTime(2026),
);

void main() {
  final people = [
    user('Amani', UserRole.superAdmin),
    user('Baraka', UserRole.admin),
    user('Neema', UserRole.choirLeader, phone: '0756660652'),
    user('Zawadi', UserRole.choirMember),
    user('Zuhura', UserRole.choirMember, email: 'zuhura@choir.org'),
  ];

  test('role names round-trip with what the database stores', () {
    for (final r in accountRoles) {
      expect(roleFromName(roleName(r)), r);
    }
    expect(roleName(UserRole.choirLeader), 'choirLeader');
    expect(roleFromName('nonsense'), isNull);
  });

  test('only the roles that open up every choir need a warning', () {
    expect(roleNeedsWarning(UserRole.superAdmin), isTrue);
    expect(roleNeedsWarning(UserRole.admin), isTrue);
    expect(roleNeedsWarning(UserRole.choirLeader), isFalse);
    expect(roleNeedsWarning(UserRole.choirMember), isFalse);
  });

  test('filters by name, email or phone, in any case', () {
    expect(filterAccountUsers(people, query: 'zu').map((u) => u.fullName), [
      'Zuhura',
    ]);
    expect(filterAccountUsers(people, query: 'CHOIR.ORG').length, 1);
    expect(filterAccountUsers(people, query: '0756').single.fullName, 'Neema');
    expect(filterAccountUsers(people, query: '  ').length, 5);
  });

  test('filters by role, together with the search', () {
    expect(filterAccountUsers(people, role: UserRole.choirMember).length, 2);
    expect(
      filterAccountUsers(
        people,
        role: UserRole.choirMember,
        query: 'zaw',
      ).single.fullName,
      'Zawadi',
    );
    expect(
      filterAccountUsers(people, role: UserRole.admin, query: 'zaw'),
      isEmpty,
    );
  });

  test('counts how many people hold each role, zero included', () {
    final counts = countByRole(people);
    expect(counts[UserRole.superAdmin], 1);
    expect(counts[UserRole.choirMember], 2);
    expect(countByRole(const [])[UserRole.admin], 0);
  });

  test('a failed role change names its real cause', () {
    expect(roleChangeFailureKey('42501'), 'arErrNotAllowed');
    expect(roleChangeFailureKey('PGRST202'), 'arErrMissing');
    expect(roleChangeFailureKey('42883'), 'arErrMissing');
    expect(roleChangeFailureKey('23505'), 'arFailed');
    expect(roleChangeFailureKey(null), 'arFailed');
  });

  test('every role has a label and a description key', () {
    for (final r in accountRoles) {
      expect(accountRoleLabelKey(r), isNotEmpty);
      expect(accountRoleDescriptionKey(r), startsWith('arDesc_'));
    }
  });
}
