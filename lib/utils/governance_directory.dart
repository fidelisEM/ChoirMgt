import '../models/models.dart';
import 'attendance_figures.dart';
import 'treasurer_report_sheet.dart';

/// The three kinds of seat. A person may hold seats in more than one, and
/// holding one never creates another.
const govBodies = ['board', 'office', 'committee'];

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');
DateTime? _stamp(Object? v) =>
    v == null ? null : DateTime.tryParse('$v')?.toLocal();
DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// A position the choir has set up (Board Chairperson, Treasurer ...).
class GovPosition {
  const GovPosition({
    required this.id,
    required this.body,
    required this.key,
    required this.name,
    this.nameSw,
    this.seats,
    this.sort = 100,
    this.active = true,
  });

  factory GovPosition.fromJson(Map<String, dynamic> j) => GovPosition(
    id: '${j['id']}',
    body: '${j['body']}',
    key: '${j['key']}',
    name: '${j['name']}',
    nameSw: j['name_sw'] as String?,
    seats: (j['seats'] as num?)?.toInt(),
    sort: (j['sort'] as num?)?.toInt() ?? 100,
    active: j['is_active'] != false,
  );

  final String id;
  final String body;
  final String key;
  final String name;
  final String? nameSw;

  /// How many people hold it at once; null means no limit.
  final int? seats;
  final int sort;
  final bool active;

  String label({bool swahili = false}) =>
      swahili && (nameSw ?? '').isNotEmpty ? nameSw! : name;
}

/// One appointment: a member in a seat for a term. Read through the database
/// function, so contact details are present only for people allowed them.
class GovAppointment {
  const GovAppointment({
    required this.id,
    required this.body,
    required this.positionId,
    required this.positionName,
    required this.memberId,
    required this.name,
    required this.appointedOn,
    required this.termStart,
    required this.status,
    this.positionNameSw,
    this.committeeId,
    this.committeeName,
    this.photo,
    this.memberNumber,
    this.phone,
    this.email,
    this.type = 'appointment',
    this.termEnd,
    this.reference,
    this.notes,
    this.endedOn,
    this.endReason,
    this.electionId,
    this.documentId,
  });

  factory GovAppointment.fromJson(Map<String, dynamic> j) => GovAppointment(
    id: '${j['id']}',
    body: '${j['body']}',
    committeeId: j['committee_id'] as String?,
    committeeName: j['committee_name'] as String?,
    positionId: '${j['position_id']}',
    positionName: '${j['position_name'] ?? ''}',
    positionNameSw: j['position_name_sw'] as String?,
    memberId: '${j['member_id']}',
    name: '${j['full_name'] ?? ''}',
    photo: j['photo'] as String?,
    memberNumber: j['member_number'] as String?,
    phone: j['phone'] as String?,
    email: j['email'] as String?,
    type: '${j['appointment_type'] ?? 'appointment'}',
    appointedOn: _day(_date(j['appointed_on']) ?? DateTime.now()),
    termStart: _day(_date(j['term_start']) ?? DateTime.now()),
    termEnd: _date(j['term_end']),
    reference: j['reference'] as String?,
    notes: j['notes'] as String?,
    status: '${j['status'] ?? 'active'}',
    endedOn: _date(j['ended_on']),
    endReason: j['end_reason'] as String?,
    electionId: j['election_id'] as String?,
    documentId: j['document_id'] as String?,
  );

  final String id;
  final String body;
  final String? committeeId;
  final String? committeeName;
  final String positionId;
  final String positionName;
  final String? positionNameSw;
  final String memberId;
  final String name;
  final String? photo;
  final String? memberNumber;
  final String? phone;
  final String? email;
  final String type;
  final DateTime appointedOn;
  final DateTime termStart;
  final DateTime? termEnd;
  final String? reference;
  final String? notes;

  /// active, term_completed, resigned, removed or suspended.
  final String status;
  final DateTime? endedOn;
  final String? endReason;
  final String? electionId;
  final String? documentId;

  String position({bool swahili = false}) =>
      swahili && (positionNameSw ?? '').isNotEmpty
      ? positionNameSw!
      : positionName;

  /// Holding the seat now: active or suspended, whatever the term says.
  bool get isCurrent => status == 'active' || status == 'suspended';

  /// Active, but the term has run out and nobody has closed it yet.
  bool isExpired(DateTime now) =>
      status == 'active' && termEnd != null && termEnd!.isBefore(_day(now));

  /// Active and serving, with the term not yet over.
  bool isServing(DateTime now) => status == 'active' && !isExpired(now);

  /// Serving, with the term ending within [days].
  bool expiresSoon(DateTime now, {int days = 90}) {
    if (!isServing(now) || termEnd == null) return false;
    return !termEnd!.isAfter(_day(now).add(Duration(days: days)));
  }

  /// "Active", "Expired" (term over, not closed), "Suspended", or how it ended.
  String phase(DateTime now) => isExpired(now) ? 'expired' : status;

  /// How long the term lasts, in whole days, when it has an end.
  int? get termDays => termEnd?.difference(termStart).inDays;
}

class GovPage {
  const GovPage({required this.rows, required this.total, this.manager = true});

  factory GovPage.fromJson(Map<String, dynamic> j) => GovPage(
    rows: [
      for (final r in (j['rows'] as List? ?? const []))
        GovAppointment.fromJson(Map<String, dynamic>.from(r as Map)),
    ],
    total: (j['total'] as num?)?.toInt() ?? 0,
    manager: j['manager'] == true,
  );

  final List<GovAppointment> rows;
  final int total;
  final bool manager;
}

/// One position's seats against the people serving in them.
class SeatLine {
  const SeatLine({
    required this.position,
    required this.holders,
    required this.expiring,
  });

  final GovPosition position;
  final List<GovAppointment> holders;
  final int expiring;

  int get filled => holders.length;
  int? get vacant =>
      position.seats == null ? null : (position.seats! - filled).clamp(0, 999);
  bool get isVacant => position.seats != null && filled < position.seats!;
}

/// The composition of a body: for each active position, who serves, how many
/// seats are empty and which terms end soon. Only people serving count
/// (active and not past their term; suspended people keep the seat but are
/// not counted as serving). Suspended people still occupy the seat.
class Composition {
  const Composition(this.lines);

  factory Composition.of(
    List<GovPosition> positions,
    List<GovAppointment> appointments,
    DateTime now,
  ) {
    final lines = <SeatLine>[];
    for (final p in [
      ...positions.where((p) => p.active),
    ]..sort((a, b) => a.sort.compareTo(b.sort))) {
      final here = [
        for (final a in appointments)
          if (a.positionId == p.id && a.isCurrent && !a.isExpired(now)) a,
      ];
      lines.add(
        SeatLine(
          position: p,
          holders: here,
          expiring: here.where((a) => a.expiresSoon(now)).length,
        ),
      );
    }
    return Composition(lines);
  }

  final List<SeatLine> lines;

  /// Seats that have a limit.
  int get seats => lines.fold(0, (a, l) => a + (l.position.seats ?? 0));
  int get filledSeats => lines.fold(
    0,
    (a, l) =>
        a +
        (l.position.seats == null
            ? 0
            : l.filled.clamp(0, l.position.seats!).toInt()),
  );
  int get vacantSeats => seats - filledSeats;
  int get members => lines.fold(0, (a, l) => a + l.filled);
  int get expiring => lines.fold(0, (a, l) => a + l.expiring);
  List<SeatLine> get vacancies => [
    for (final l in lines)
      if (l.isVacant) l,
  ];
}

/// Why an appointment cannot be made, as a translation key; null when fine.
String? appointmentProblem({
  required String? memberId,
  required String? positionId,
  required DateTime? appointedOn,
  required DateTime? termStart,
  DateTime? termEnd,
  Iterable<GovAppointment> current = const [],
  GovPosition? position,
  String? committeeId,
}) {
  if (memberId == null) return 'gvPickMember';
  if (positionId == null) return 'gvPickPosition';
  if (appointedOn == null || termStart == null) return 'gvDatesRequired';
  if (termEnd != null && termEnd.isBefore(termStart)) return 'gvTermEndBefore';
  final same = [
    for (final a in current)
      if (a.isCurrent &&
          a.positionId == positionId &&
          a.committeeId == committeeId)
        a,
  ];
  if (same.any((a) => a.memberId == memberId)) return 'gvAlreadyHolds';
  if (position?.seats != null && same.length >= position!.seats!) {
    return 'gvSeatsFull';
  }
  return null;
}

/// A committee.
class GovCommittee {
  const GovCommittee({
    required this.id,
    required this.name,
    this.description = '',
    this.responsibilities = '',
    this.status = 'active',
  });

  factory GovCommittee.fromJson(Map<String, dynamic> j) => GovCommittee(
    id: '${j['id']}',
    name: '${j['name']}',
    description: '${j['description'] ?? ''}',
    responsibilities: '${j['responsibilities'] ?? ''}',
    status: '${j['status'] ?? 'active'}',
  );

  final String id;
  final String name;
  final String description;
  final String responsibilities;
  final String status;
  bool get isActive => status == 'active';
}

class GovDocument {
  const GovDocument({
    required this.id,
    required this.title,
    required this.category,
    required this.filePath,
    required this.version,
    required this.access,
    required this.uploadedAt,
    this.description = '',
    this.fileName,
    this.committeeId,
    this.meetingId,
    this.archivedAt,
    this.uploadedBy,
  });

  factory GovDocument.fromJson(Map<String, dynamic> j) => GovDocument(
    id: '${j['id']}',
    title: '${j['title']}',
    category: '${j['category'] ?? 'other'}',
    description: '${j['description'] ?? ''}',
    filePath: '${j['file_path']}',
    fileName: j['file_name'] as String?,
    version: (j['version'] as num?)?.toInt() ?? 1,
    access: '${j['access'] ?? 'governance'}',
    committeeId: j['committee_id'] as String?,
    meetingId: j['meeting_id'] as String?,
    archivedAt: _stamp(j['archived_at']),
    uploadedAt: _stamp(j['uploaded_at']) ?? DateTime.now(),
    uploadedBy: j['uploader'] as String?,
  );

  final String id;
  final String title;
  final String category;
  final String description;
  final String filePath;
  final String? fileName;
  final int version;
  final String access;
  final String? committeeId;
  final String? meetingId;
  final DateTime? archivedAt;
  final DateTime uploadedAt;
  final String? uploadedBy;
  bool get isArchived => archivedAt != null;
}

const govDocumentCategories = [
  'constitution',
  'appointment_letter',
  'election_record',
  'minutes',
  'committee_report',
  'policy',
  'resolution',
  'annual_report',
  'other',
];

class GovElection {
  const GovElection({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.heldOn,
    this.outcome = '',
    this.notes = '',
    this.committeeId,
  });

  factory GovElection.fromJson(Map<String, dynamic> j) => GovElection(
    id: '${j['id']}',
    kind: '${j['kind'] ?? 'election'}',
    title: '${j['title']}',
    body: '${j['body'] ?? 'board'}',
    heldOn: _day(_date(j['held_on']) ?? DateTime.now()),
    outcome: '${j['outcome'] ?? ''}',
    notes: '${j['notes'] ?? ''}',
    committeeId: j['committee_id'] as String?,
  );

  final String id;
  final String kind;
  final String title;
  final String body;
  final DateTime heldOn;
  final String outcome;
  final String notes;
  final String? committeeId;
}

class GovNomination {
  const GovNomination({
    required this.id,
    required this.memberId,
    required this.positionId,
    required this.outcome,
    this.votes,
  });

  factory GovNomination.fromJson(Map<String, dynamic> j) => GovNomination(
    id: '${j['id']}',
    memberId: '${j['member_id']}',
    positionId: '${j['position_id']}',
    outcome: '${j['outcome'] ?? 'nominated'}',
    votes: (j['votes'] as num?)?.toInt(),
  );

  final String id;
  final String memberId;
  final String positionId;

  /// nominated, elected, not_elected or withdrew.
  final String outcome;
  final int? votes;
}

/// One line of the governance history.
class GovChange {
  const GovChange({
    required this.entity,
    required this.action,
    required this.at,
    this.oldValue,
    this.newValue,
    this.note,
    this.by,
  });

  factory GovChange.fromJson(Map<String, dynamic> j) => GovChange(
    entity: '${j['entity']}',
    action: '${j['action']}',
    at: _stamp(j['changed_at']) ?? DateTime.now(),
    oldValue: j['old_value'] as String?,
    newValue: j['new_value'] as String?,
    note: j['note'] as String?,
    by: j['by'] as String?,
  );

  final String entity;
  final String action;
  final DateTime at;
  final String? oldValue;
  final String? newValue;
  final String? note;
  final String? by;
}

/// The overview's numbers. A null could not be read.
class GovOverview {
  const GovOverview({
    this.board,
    this.office,
    this.committees,
    this.meetings,
    this.pending,
    this.active,
    this.expired,
    this.expiring,
    this.nextMeetings = const [],
    this.recentDecisions = const [],
    this.recentActivity = const [],
  });

  factory GovOverview.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : null;
    List<Map<String, dynamic>> list(Object? v) => [
      for (final e in (v as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    return GovOverview(
      board: n(j['board']),
      office: n(j['office']),
      committees: n(j['committees']),
      meetings: n(j['meetings']),
      pending: n(j['pending']),
      active: n(j['active']),
      expired: n(j['expired']),
      expiring: n(j['expiring']),
      nextMeetings: list(j['next_meetings']),
      recentDecisions: list(j['recent_decisions']),
      recentActivity: [
        for (final e in list(j['recent_activity'])) GovChange.fromJson(e),
      ],
    );
  }

  final int? board;
  final int? office;
  final int? committees;
  final int? meetings;
  final int? pending;
  final int? active;
  final int? expired;
  final int? expiring;
  final List<Map<String, dynamic>> nextMeetings;
  final List<Map<String, dynamic>> recentDecisions;
  final List<GovChange> recentActivity;
}

/// One invitee of a meeting and what was noted for them.
class MeetingMark {
  const MeetingMark({
    required this.meetingId,
    required this.memberId,
    required this.status,
    this.reason,
  });

  factory MeetingMark.fromJson(Map<String, dynamic> j) => MeetingMark(
    meetingId: '${j['meeting_id']}',
    memberId: '${j['member_id']}',
    status: '${j['status'] ?? 'invited'}',
    reason: j['reason'] as String?,
  );

  final String meetingId;
  final String memberId;

  /// invited (not yet marked), present, late, absent or excused.
  final String status;
  final String? reason;
}

/// Counts of a meeting's marks with the one attendance rate the Attendance
/// screen uses. People still only "invited" are not counted for or against.
AttendanceCounts meetingCounts(Iterable<MeetingMark> marks) {
  var c = const AttendanceCounts();
  for (final m in marks) {
    c =
        c +
        AttendanceCounts(
          present: m.status == 'present' ? 1 : 0,
          late: m.status == 'late' ? 1 : 0,
          absent: m.status == 'absent' ? 1 : 0,
          excused: m.status == 'excused' ? 1 : 0,
        );
  }
  return c;
}

/// Each member's marks across [marks], for the board attendance report.
Map<String, AttendanceCounts> attendanceByMember(Iterable<MeetingMark> marks) {
  final out = <String, AttendanceCounts>{};
  for (final m in marks) {
    out[m.memberId] =
        (out[m.memberId] ?? const AttendanceCounts()) + meetingCounts([m]);
  }
  return out;
}

String _pct(AttendanceCounts c) =>
    c.rate == null ? '—' : '${c.rate!.toStringAsFixed(1)}%';

String _d(DateTime? d, String Function(DateTime) f) => d == null ? '' : f(d);

/// The reports, as tables. Each names the choir and when it was made.
class GovReports {
  GovReports(this.t, this.date, this.now, this.swahili);

  final String Function(String) t;
  final String Function(DateTime) date;
  final DateTime now;
  final bool swahili;

  ReportSection _head(
    String choir,
    String by, [
    List<List<String>> extra = const [],
  ]) => ReportSection(
    title: t('atExportDetails'),
    headers: [t('mdExportItem'), t('mdExportValue')],
    rows: [
      [t('mdExportChoir'), choir],
      ...extra,
      [t('mdExportedBy'), by],
      [t('mdExportedAt'), date(now)],
    ],
  );

  List<String> _row(GovAppointment a, {bool contact = false}) => [
    a.name,
    a.memberNumber ?? '',
    a.position(swahili: swahili),
    t('gvType_${a.type}'),
    date(a.appointedOn),
    date(a.termStart),
    _d(a.termEnd, date),
    t('gvPhase_${a.phase(now)}'),
    if (contact) a.phone ?? '',
  ];

  List<String> _headers({bool contact = false}) => [
    t('mdMember'),
    t('mdMemberId'),
    t('gvPosition'),
    t('gvAppointmentType'),
    t('gvAppointedOn'),
    t('gvTermStart'),
    t('gvTermEnd'),
    t('evStatus'),
    if (contact) t('phone'),
  ];

  /// Who serves now, in [title] (board or office bearers).
  List<ReportSection> current({
    required String choir,
    required String by,
    required String title,
    required List<GovAppointment> rows,
    bool contact = false,
  }) => [
    _head(choir, by, [
      [t('gvTotal'), '${rows.length}'],
    ]),
    ReportSection(
      title: title,
      headers: _headers(contact: contact),
      rows: [for (final a in rows) _row(a, contact: contact)],
    ),
  ];

  /// Seats filled and vacant, and terms that end soon.
  List<ReportSection> composition({
    required String choir,
    required String by,
    required String title,
    required Composition comp,
  }) => [
    _head(choir, by, [
      [t('gvSeats'), '${comp.seats}'],
      [t('gvFilled'), '${comp.filledSeats}'],
      [t('gvVacant'), '${comp.vacantSeats}'],
      [t('gvExpiring'), '${comp.expiring}'],
    ]),
    ReportSection(
      title: title,
      headers: [
        t('gvPosition'),
        t('gvSeats'),
        t('gvFilled'),
        t('gvVacant'),
        t('gvHolders'),
        t('gvExpiring'),
      ],
      rows: [
        for (final l in comp.lines)
          [
            l.position.label(swahili: swahili),
            l.position.seats?.toString() ?? '—',
            '${l.filled}',
            l.vacant?.toString() ?? '—',
            l.holders.map((h) => h.name).join(', '),
            '${l.expiring}',
          ],
      ],
    ),
  ];

  /// Everyone ever appointed, with terms and how they ended.
  List<ReportSection> tenure({
    required String choir,
    required String by,
    required List<GovAppointment> rows,
    String? titleKey,
  }) => [
    _head(choir, by, [
      [t('gvTotal'), '${rows.length}'],
    ]),
    ReportSection(
      title: t(titleKey ?? 'gvTenureReport'),
      headers: [
        ..._headers(),
        t('gvEndedOn'),
        t('gvEndReason'),
        t('gvReference'),
      ],
      rows: [
        for (final a in rows)
          [
            ..._row(a),
            _d(a.endedOn, date),
            a.endReason ?? '',
            a.reference ?? '',
          ],
      ],
    ),
  ];

  /// The members of each committee.
  List<ReportSection> committees({
    required String choir,
    required String by,
    required List<GovCommittee> committees,
    required List<GovAppointment> rows,
  }) => [
    _head(choir, by, [
      [t('gvCommittees'), '${committees.length}'],
    ]),
    ReportSection(
      title: t('gvCommitteeReport'),
      headers: [
        t('gvCommittee'),
        t('evStatus'),
        t('mdMember'),
        t('gvPosition'),
        t('gvTermStart'),
        t('gvTermEnd'),
      ],
      rows: [
        for (final c in committees)
          for (final a in rows.where((a) => a.committeeId == c.id))
            [
              c.name,
              t('gvCommitteeStatus_${c.status}'),
              a.name,
              a.position(swahili: swahili),
              date(a.termStart),
              _d(a.termEnd, date),
            ],
      ],
    ),
  ];

  /// Meetings with their attendance.
  List<ReportSection> meetings({
    required String choir,
    required String by,
    required List<BoardMeeting> meetings,
    required Map<String, List<MeetingMark>> marks,
  }) => [
    _head(choir, by, [
      [t('gvTotal'), '${meetings.length}'],
    ]),
    ReportSection(
      title: t('gvMeetingReport'),
      headers: [
        t('evTitle'),
        t('gvMeetingType'),
        t('atDate'),
        t('evVenue'),
        t('evStatus'),
        t('atPresent'),
        t('atLate'),
        t('atAbsent'),
        t('atExcused'),
        t('atRate'),
      ],
      rows: [
        for (final m in meetings)
          () {
            final c = meetingCounts(marks[m.id] ?? const []);
            return [
              m.title,
              t('gvMeetingType_${m.type}'),
              date(m.heldAt),
              m.venue,
              t('gvState_${m.state ?? 'held'}'),
              '${c.present}',
              '${c.late}',
              '${c.absent}',
              '${c.excused}',
              _pct(c),
            ];
          }(),
      ],
    ),
  ];

  /// Board members' attendance across the meetings in [marks].
  List<ReportSection> boardAttendance({
    required String choir,
    required String by,
    required Map<String, String> names,
    required List<MeetingMark> marks,
  }) {
    final per = attendanceByMember(marks);
    final ids = per.keys.toList()
      ..sort((a, b) => (names[a] ?? '').compareTo(names[b] ?? ''));
    return [
      _head(choir, by),
      ReportSection(
        title: t('gvBoardAttendanceReport'),
        headers: [
          t('mdMember'),
          t('atPresent'),
          t('atLate'),
          t('atAbsent'),
          t('atExcused'),
          t('atRate'),
        ],
        rows: [
          for (final id in ids)
            [
              names[id] ?? '',
              '${per[id]!.present}',
              '${per[id]!.late}',
              '${per[id]!.absent}',
              '${per[id]!.excused}',
              _pct(per[id]!),
            ],
        ],
      ),
    ];
  }

  /// Decisions and resolutions.
  List<ReportSection> decisions({
    required String choir,
    required String by,
    required List<BoardResolution> rows,
  }) => [
    _head(choir, by, [
      [t('gvTotal'), '${rows.length}'],
    ]),
    ReportSection(
      title: t('gvDecisionsReport'),
      headers: [
        t('gvResolutionNo'),
        t('evTitle'),
        t('evStatus'),
        t('gvApprovedOn'),
        t('gvDeadline'),
        t('gvImplementationNotes'),
      ],
      rows: [
        for (final r in rows)
          [
            r.resolutionNo ?? '',
            r.title,
            t('gvRes_${r.status.value}'),
            _d(r.decidedAt, date),
            _d(r.deadline, date),
            r.implementationNotes,
          ],
      ],
    ),
  ];
}
