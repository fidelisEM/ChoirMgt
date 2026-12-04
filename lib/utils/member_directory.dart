import '../models/choir_member_model.dart';
import 'member_role_labels.dart';
import 'treasurer_report_sheet.dart';

/// How the member list is ordered.
enum MemberSort { name, memberId, joined, status }

extension MemberSortValue on MemberSort {
  /// The word the database understands.
  String get value => switch (this) {
    MemberSort.name => 'name',
    MemberSort.memberId => 'member_id',
    MemberSort.joined => 'joined',
    MemberSort.status => 'status',
  };
}

/// What to look for in a choir's members. Everything here is sent to the
/// database, which searches, filters, sorts and pages.
class MemberQuery {
  const MemberQuery({
    this.text = '',
    this.status,
    this.voice,
    this.role,
    this.joinedFrom,
    this.joinedTo,
    this.sort = MemberSort.name,
    this.descending = false,
    this.page = 0,
    this.pageSize = 20,
  });

  final String text;

  /// active, inactive or suspended; null for all.
  final String? status;

  /// A voice part, or 'none' for members whose voice part is not recorded.
  final String? voice;

  /// A role name (MemberRole.name), main or extra; null for all.
  final String? role;
  final DateTime? joinedFrom;
  final DateTime? joinedTo;
  final MemberSort sort;
  final bool descending;
  final int page;
  final int pageSize;

  /// Whether anything narrows the list.
  bool get filtered =>
      text.trim().isNotEmpty ||
      status != null ||
      voice != null ||
      role != null ||
      joinedFrom != null ||
      joinedTo != null;

  MemberQuery copyWith({
    String? text,
    Object? status = _keep,
    Object? voice = _keep,
    Object? role = _keep,
    Object? joinedFrom = _keep,
    Object? joinedTo = _keep,
    MemberSort? sort,
    bool? descending,
    int? page,
    int? pageSize,
  }) => MemberQuery(
    text: text ?? this.text,
    status: identical(status, _keep) ? this.status : status as String?,
    voice: identical(voice, _keep) ? this.voice : voice as String?,
    role: identical(role, _keep) ? this.role : role as String?,
    joinedFrom: identical(joinedFrom, _keep)
        ? this.joinedFrom
        : joinedFrom as DateTime?,
    joinedTo: identical(joinedTo, _keep)
        ? this.joinedTo
        : joinedTo as DateTime?,
    sort: sort ?? this.sort,
    descending: descending ?? this.descending,
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
  );

  static const _keep = Object();
}

/// One member as the list shows them.
class MemberRow {
  const MemberRow({
    required this.id,
    required this.choirId,
    required this.userId,
    required this.memberId,
    required this.status,
    required this.role,
    required this.metadata,
    required this.name,
    this.joined,
    this.email,
    this.phone,
    this.photo,
  });

  factory MemberRow.fromJson(String choirId, Map<String, dynamic> j) {
    final meta = j['metadata'];
    return MemberRow(
      id: '${j['id']}',
      choirId: choirId,
      userId: j['user_id'] == null ? null : '${j['user_id']}',
      memberId: '${j['member_id'] ?? ''}',
      joined: DateTime.tryParse('${j['joined'] ?? ''}')?.toLocal(),
      status: '${j['status'] ?? 'active'}',
      role: '${j['role'] ?? 'choir'}',
      metadata: meta is Map ? Map<String, dynamic>.from(meta) : const {},
      name: '${j['full_name'] ?? ''}',
      email: j['email'] as String?,
      phone: j['phone'] as String?,
      photo: j['photo'] as String?,
    );
  }

  final String id;
  final String choirId;
  final String? userId;
  final String memberId;
  final DateTime? joined;
  final String status;
  final String role;
  final Map<String, dynamic> metadata;
  final String name;

  /// Only for people who manage members; null for everyone else.
  final String? email;
  final String? phone;
  final String? photo;

  String? get voicePart {
    final v = metadata['voice_part'];
    return v is String && v.isNotEmpty ? v : null;
  }

  /// The main role and any extra ones, as role names.
  List<String> get roleNames => [
    role,
    for (final r in extraRolesFromMetadata(metadata)) r.name,
  ];

  /// What a leader's position is, when they have one.
  String? get position {
    final p = metadata['position'];
    return p is String && p.trim().isNotEmpty ? p.trim() : null;
  }

  /// The map the member's own screens (profile and edit) are given: the same
  /// shape as a row of `choir_members` with its user.
  Map<String, dynamic> toDetailMap() => {
    'id': id,
    'choir_id': choirId,
    'user_id': userId,
    'registration_number': memberId,
    'join_date': joined?.toIso8601String(),
    'status': status,
    'role': role,
    'level': 'choir',
    'metadata': metadata,
    'users': {
      'id': userId,
      'full_name': name,
      'email': email,
      'phone_number': phone,
      'profile_image_url': photo,
    },
  };
}

class MemberPage {
  const MemberPage({
    required this.rows,
    required this.total,
    required this.canSeeContact,
  });

  final List<MemberRow> rows;

  /// How many members match, across all pages.
  final int total;

  /// Whether phone and email were returned.
  final bool canSeeContact;

  int pages(int pageSize) =>
      total == 0 ? 1 : (total + pageSize - 1) ~/ pageSize;
}

/// The cards at the top: counts for the whole choir. A null is a figure that
/// could not be read; it is never shown as zero.
class MemberSummary {
  const MemberSummary({
    this.total,
    this.active,
    this.inactive,
    this.suspended,
    this.newMembers,
    this.pending,
  });

  factory MemberSummary.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : null;
    return MemberSummary(
      total: n(j['total']),
      active: n(j['active']),
      inactive: n(j['inactive']),
      suspended: n(j['suspended']),
      newMembers: n(j['new']),
      pending: n(j['pending']),
    );
  }

  final int? total;
  final int? active;
  final int? inactive;
  final int? suspended;
  final int? newMembers;
  final int? pending;
}

/// One entry of a member's history.
class MemberChange {
  const MemberChange({
    required this.field,
    required this.at,
    this.oldValue,
    this.newValue,
    this.reason,
    this.by,
  });

  final String field;
  final DateTime at;
  final String? oldValue;
  final String? newValue;
  final String? reason;
  final String? by;
}

/// The tables for an export of [rows]: the choir and the filters used, then
/// the members. Phone and email are in it only when [contact] is true, so an
/// export holds nothing its maker could not see on the screen. No money
/// figures: this is a list of people.
List<ReportSection> memberExportSections({
  required List<MemberRow> rows,
  required String choirName,
  required MemberQuery query,
  required bool contact,
  required String Function(String key) t,
  required String Function(DateTime) date,
  required String exportedBy,
  required DateTime exportedAt,
}) {
  String roles(MemberRow m) => [
    for (final name in m.roleNames)
      if (name != MemberRole.choir.name) t('mdRole_$name'),
    if (m.position != null) m.position!,
  ].join(', ');

  final filters = <List<String>>[
    [t('mdExportChoir'), choirName],
    if (query.status != null) [t('status'), t('mdStatus_${query.status}')],
    if (query.voice != null)
      [
        t('mdVoice'),
        query.voice == 'none' ? t('mdVoiceNone') : t('mdVoice_${query.voice}'),
      ],
    if (query.role != null) [t('mdRoleFilter'), t('mdRole_${query.role}')],
    if (query.joinedFrom != null) [t('mdJoinedFrom'), date(query.joinedFrom!)],
    if (query.joinedTo != null) [t('mdJoinedTo'), date(query.joinedTo!)],
    if (query.text.trim().isNotEmpty) [t('mdSearch'), query.text.trim()],
    [t('mdExportCount'), '${rows.length}'],
    [t('mdExportedBy'), exportedBy],
    [t('mdExportedAt'), date(exportedAt)],
  ];

  return [
    ReportSection(
      title: t('mdExportDetails'),
      headers: [t('mdExportItem'), t('mdExportValue')],
      rows: filters,
    ),
    ReportSection(
      title: t('members'),
      headers: [
        t('mdMember'),
        t('mdMemberId'),
        t('mdVoice'),
        t('mdRoles'),
        if (contact) t('phone'),
        if (contact) t('email'),
        t('mdJoined'),
        t('status'),
      ],
      rows: [
        for (final m in rows)
          [
            m.name,
            m.memberId,
            m.voicePart == null ? '' : t('mdVoice_${m.voicePart}'),
            roles(m),
            if (contact) m.phone ?? '',
            if (contact) m.email ?? '',
            m.joined == null ? '' : date(m.joined!),
            t('mdStatus_${m.status}'),
          ],
      ],
    ),
  ];
}
