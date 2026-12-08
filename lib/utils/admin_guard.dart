/// Whether a member counts as an Admin of their choir: their role is Admin, or
/// Admin is one of their extra roles. Mirrors the database rule
/// (migration 052), so the screen can say no before asking.
bool isAdminMember(String role, Object? metadata) {
  if (role == 'admin') return true;
  if (metadata is Map) {
    final extra = metadata['extra_roles'];
    if (extra is List) return extra.contains('admin');
  }
  return false;
}

/// Whether this change takes an active Admin out of the Admin seat: the role
/// moves away from Admin, or the member stops being active.
bool losesAdminSeat({
  required String roleBefore,
  required Object? metadataBefore,
  required String statusBefore,
  required String roleAfter,
  required Object? metadataAfter,
  required String statusAfter,
}) {
  final was =
      statusBefore == 'active' && isAdminMember(roleBefore, metadataBefore);
  final still =
      statusAfter == 'active' && isAdminMember(roleAfter, metadataAfter);
  return was && !still;
}
