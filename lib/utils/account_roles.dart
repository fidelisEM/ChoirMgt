import '../models/user_model.dart';

/// The four account roles, from the most to the least powerful.
const accountRoles = [
  UserRole.superAdmin,
  UserRole.admin,
  UserRole.choirLeader,
  UserRole.choirMember,
];

/// The name stored in the database: superAdmin, admin, choirLeader...
String roleName(UserRole role) => role.toString().split('.').last;

/// The role stored under [name], or null when it is not one of the four.
UserRole? roleFromName(String name) {
  for (final r in UserRole.values) {
    if (roleName(r) == name) return r;
  }
  return null;
}

/// The translation key for a role's name.
String accountRoleLabelKey(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return 'superAdministrator';
    case UserRole.admin:
      return 'administrator';
    case UserRole.choirLeader:
      return 'choirLeader';
    case UserRole.choirMember:
      return 'choirMember';
  }
}

/// The translation key for what a role is allowed to do.
String accountRoleDescriptionKey(UserRole role) => 'arDesc_${roleName(role)}';

/// Roles that open up every choir ask for a second confirmation.
bool roleNeedsWarning(UserRole role) =>
    role == UserRole.superAdmin || role == UserRole.admin;

/// People matching [query] (name, email or phone) and, when given, [role].
List<UserModel> filterAccountUsers(
  List<UserModel> users, {
  String query = '',
  UserRole? role,
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final u in users)
      if ((role == null || u.role == role) &&
          (q.isEmpty ||
              u.fullName.toLowerCase().contains(q) ||
              u.email.toLowerCase().contains(q) ||
              u.phoneNumber.toLowerCase().contains(q)))
        u,
  ];
}

/// How many people hold each role.
Map<UserRole, int> countByRole(Iterable<UserModel> users) {
  final counts = {for (final r in accountRoles) r: 0};
  for (final u in users) {
    counts[u.role] = (counts[u.role] ?? 0) + 1;
  }
  return counts;
}

/// Which message explains a failed role change, from the database error code:
/// 42501 means the person may not do it; PGRST202 and 42883 mean a function
/// it needs has not been installed (migrations 037 and 040).
String roleChangeFailureKey(String? code) {
  switch (code) {
    case '42501':
      return 'arErrNotAllowed';
    case 'PGRST202':
    case '42883':
      return 'arErrMissing';
    default:
      return 'arFailed';
  }
}
