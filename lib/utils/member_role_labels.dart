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

/// The position and committee a member's roles need, kept in their metadata.
///
/// They count whether the role is the main one or an extra one, so a member
/// whose main role is Admin and who is also a Leader (say the Secretary) keeps
/// that position and gets the rights that come with it. Leaders and trainers
/// share the single `position` entry; when someone is both, it is the
/// leader's.
Map<String, dynamic> roleDetailsMetadata({
  required MemberRole mainRole,
  List<MemberRole> extraRoles = const [],
  String? position,
  String? committee,
}) {
  bool holds(MemberRole r) => mainRole == r || extraRoles.contains(r);
  final details = <String, dynamic>{};
  if (position != null &&
      position.isNotEmpty &&
      (holds(MemberRole.leader) || holds(MemberRole.trainer))) {
    details['position'] = position;
  }
  if (committee != null &&
      committee.isNotEmpty &&
      holds(MemberRole.committee)) {
    details['committee'] = committee;
  }
  return details;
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
