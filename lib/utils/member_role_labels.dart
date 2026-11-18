import 'package:flutter/widgets.dart';

import '../models/models.dart';
import 'app_translations.dart';

/// A member's main role is the `role` column; any further roles they hold
/// (say a secretary who is also the choir admin) are kept as names under
/// `extra_roles` in the member's metadata.
List<MemberRole> extraRolesFromMetadata(Object? metadata) {
  if (metadata is! Map) return const [];
  final names = metadata['extra_roles'];
  if (names is! List) return const [];
  return [
    for (final name in names)
      for (final role in MemberRole.values)
        if (role.name == name) role,
  ];
}

String memberRoleLabel(BuildContext context, MemberRole role) {
  switch (role) {
    case MemberRole.admin:
      return context.tr('memberRoleAdmin');
    case MemberRole.leader:
      return context.tr('memberRoleLeader');
    case MemberRole.committee:
      return context.tr('memberRoleCommittee');
    case MemberRole.board:
      return context.tr('memberRoleBoard');
    case MemberRole.choir:
      return context.tr('memberRoleChoirMemberLabel');
    case MemberRole.patron:
      return context.tr('memberRolePatron');
    case MemberRole.trainer:
      return context.tr('memberRoleTrainer');
  }
}
