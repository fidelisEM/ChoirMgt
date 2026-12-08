import 'member_role_labels.dart';
import '../models/models.dart';

/// The three people whose names go under the signature lines.
class SignatoryNames {
  const SignatoryNames({
    this.patron = '',
    this.chairperson = '',
    this.secretary = '',
  });

  final String patron;
  final String chairperson;
  final String secretary;
}

/// Picks the choir patron, chairperson and secretary from the choir's members
/// (rows with `role`, `metadata` and the joined `users`). A name is left empty
/// when nobody holds that office, so the line stays free for a hand-written
/// one.
SignatoryNames pickSignatories(List<Map<String, dynamic>> members) {
  String name(Map<String, dynamic> m) {
    final user = m['users'];
    if (user is! Map) return '';
    final full = (user['full_name'] ?? '') as String;
    return full.trim();
  }

  String position(Map<String, dynamic> m) {
    final meta = m['metadata'];
    return meta is Map
        ? ((meta['position'] ?? '') as String).trim().toLowerCase()
        : '';
  }

  bool isPatron(Map<String, dynamic> m) =>
      m['role'] == MemberRole.patron.name ||
      extraRolesFromMetadata(m['metadata']).contains(MemberRole.patron);

  bool isLeaderAt(Map<String, dynamic> m, String title) =>
      m['role'] == MemberRole.leader.name && position(m) == title;

  String firstWhere(bool Function(Map<String, dynamic>) test) {
    for (final m in members) {
      if (test(m) && name(m).isNotEmpty) return name(m);
    }
    return '';
  }

  return SignatoryNames(
    patron: firstWhere(isPatron),
    chairperson: firstWhere((m) => isLeaderAt(m, 'chairperson')),
    secretary: firstWhere((m) => isLeaderAt(m, 'secretary')),
  );
}

/// Splits a name like "Choir of the Presentation of the Lord - Burka" into the
/// choir and its place. The place is empty when there is no separator.
({String name, String place}) splitChoirName(String full) {
  final match = RegExp(r'^(.*\S)\s+[-–—]\s+(\S.*)$').firstMatch(full.trim());
  if (match == null) return (name: full.trim(), place: '');
  return (name: match.group(1)!, place: match.group(2)!);
}
