class BoardMeeting {
  const BoardMeeting({
    required this.id,
    required this.choirId,
    required this.title,
    required this.heldAt,
    this.kind = 'board',
    this.venue = '',
    this.agenda = '',
    this.minutes = '',
    this.approved = false,
  });

  factory BoardMeeting.fromJson(Map<String, dynamic> json) => BoardMeeting(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    title: (json['title'] ?? '') as String,
    kind: (json['kind'] ?? 'board') as String,
    heldAt: DateTime.parse(json['held_at'] as String).toLocal(),
    venue: (json['venue'] ?? '') as String,
    agenda: (json['agenda'] ?? '') as String,
    minutes: (json['minutes'] ?? '') as String,
    approved: json['status'] == 'approved',
  );

  final String id;
  final String choirId;
  final String title;

  /// board, committee or general
  final String kind;
  final DateTime heldAt;
  final String venue;
  final String agenda;
  final String minutes;

  /// Minutes stay a draft until the board approves them.
  final bool approved;
}

enum ResolutionStatus {
  proposed,
  approved,
  rejected,
  deferred,
  implemented;

  static ResolutionStatus fromValue(Object? value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => ResolutionStatus.proposed,
  );
}

class BoardResolution {
  const BoardResolution({
    required this.id,
    required this.choirId,
    required this.title,
    this.meetingId,
    this.description = '',
    this.status = ResolutionStatus.proposed,
    this.responsibleId,
    this.deadline,
    this.implementationNotes = '',
    this.decidedAt,
  });

  factory BoardResolution.fromJson(Map<String, dynamic> json) =>
      BoardResolution(
        id: (json['id'] ?? '') as String,
        choirId: (json['choir_id'] ?? '') as String,
        meetingId: json['meeting_id'] as String?,
        title: (json['title'] ?? '') as String,
        description: (json['description'] ?? '') as String,
        status: ResolutionStatus.fromValue(json['status']),
        responsibleId: json['responsible_id'] as String?,
        deadline: json['deadline'] == null
            ? null
            : DateTime.tryParse(json['deadline'] as String),
        implementationNotes: (json['implementation_notes'] ?? '') as String,
        decidedAt: json['decided_at'] == null
            ? null
            : DateTime.tryParse(json['decided_at'] as String),
      );

  final String id;
  final String choirId;
  final String? meetingId;
  final String title;
  final String description;
  final ResolutionStatus status;
  final String? responsibleId;
  final DateTime? deadline;
  final String implementationNotes;
  final DateTime? decidedAt;

  /// Approved, not yet carried out, and past its deadline.
  bool isOverdue(DateTime now) =>
      status == ResolutionStatus.approved &&
      deadline != null &&
      now.isAfter(deadline!.add(const Duration(days: 1)));
}

class ResolutionVote {
  const ResolutionVote({
    required this.resolutionId,
    required this.userId,
    required this.vote,
  });

  factory ResolutionVote.fromJson(Map<String, dynamic> json) => ResolutionVote(
    resolutionId: (json['resolution_id'] ?? '') as String,
    userId: (json['user_id'] ?? '') as String,
    vote: (json['vote'] ?? 'abstain') as String,
  );

  final String resolutionId;
  final String userId;

  /// approve, reject or abstain
  final String vote;
}

class BoardObjective {
  const BoardObjective({
    required this.id,
    required this.choirId,
    required this.year,
    required this.title,
    this.description = '',
    this.progress = 0,
    this.status = 'planned',
    this.ownerId,
  });

  factory BoardObjective.fromJson(Map<String, dynamic> json) => BoardObjective(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    year: (json['year'] ?? DateTime.now().year) as int,
    title: (json['title'] ?? '') as String,
    description: (json['description'] ?? '') as String,
    progress: (json['progress'] ?? 0) as int,
    status: (json['status'] ?? 'planned') as String,
    ownerId: json['owner_id'] as String?,
  );

  final String id;
  final String choirId;
  final int year;
  final String title;
  final String description;
  final int progress;

  /// planned, in_progress, achieved or dropped
  final String status;
  final String? ownerId;
}

class BoardRisk {
  const BoardRisk({
    required this.id,
    required this.choirId,
    required this.title,
    this.description = '',
    this.likelihood = 2,
    this.impact = 2,
    this.status = 'open',
    this.ownerId,
    this.mitigation = '',
  });

  factory BoardRisk.fromJson(Map<String, dynamic> json) => BoardRisk(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    title: (json['title'] ?? '') as String,
    description: (json['description'] ?? '') as String,
    likelihood: (json['likelihood'] ?? 2) as int,
    impact: (json['impact'] ?? 2) as int,
    status: (json['status'] ?? 'open') as String,
    ownerId: json['owner_id'] as String?,
    mitigation: (json['mitigation'] ?? '') as String,
  );

  final String id;
  final String choirId;
  final String title;
  final String description;

  /// 1 low, 2 medium, 3 high
  final int likelihood;
  final int impact;

  /// open, mitigating or closed
  final String status;
  final String? ownerId;
  final String mitigation;

  int get score => likelihood * impact;

  /// low (1-2), medium (3-4) or high (6-9)
  String get level => score >= 6 ? 'high' : (score >= 3 ? 'medium' : 'low');

  bool get isOpen => status != 'closed';
}
