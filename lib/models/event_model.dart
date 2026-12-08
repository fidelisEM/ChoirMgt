enum RsvpResponse {
  going('going'),
  notGoing('not_going'),
  maybe('maybe');

  const RsvpResponse(this.value);

  /// The value stored in the database.
  final String value;

  static RsvpResponse? fromValue(Object? value) {
    for (final r in values) {
      if (r.value == value) return r;
    }
    return null;
  }
}

enum EventStatus {
  draft,
  published,
  cancelled;

  static EventStatus fromValue(Object? value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => EventStatus.published,
  );
}

/// A kind of event (rehearsal, retreat, ...). Rows without a choir are the
/// defaults; a choir admin adds the choir's own.
class EventCategory {
  const EventCategory({
    required this.id,
    required this.key,
    required this.name,
    this.choirId,
    this.color = '#6366F1',
    this.registrationDefault = false,
  });

  factory EventCategory.fromJson(Map<String, dynamic> json) => EventCategory(
    id: (json['id'] ?? '') as String,
    choirId: json['choir_id'] as String?,
    key: (json['key'] ?? 'other') as String,
    name: (json['name'] ?? '') as String,
    color: (json['color'] ?? '#6366F1') as String,
    registrationDefault: (json['registration_default'] ?? false) as bool,
  );

  final String id;
  final String? choirId;
  final String key;
  final String name;
  final String color;

  /// Whether new events of this kind start with registration switched on.
  final bool registrationDefault;

  bool get isRehearsal => key == 'rehearsal';
  bool get isDefault => choirId == null;
}

class EventLink {
  const EventLink({required this.title, required this.url});

  factory EventLink.fromJson(Map<String, dynamic> json) => EventLink(
    title: (json['title'] ?? '') as String,
    url: (json['url'] ?? '') as String,
  );

  final String title;
  final String url;

  Map<String, dynamic> toJson() => {'title': title, 'url': url};
}

class EventModel {
  const EventModel({
    required this.id,
    required this.choirId,
    required this.title,
    required this.startsAt,
    this.categoryId,
    this.description = '',
    this.venue = '',
    this.endsAt,
    this.status = EventStatus.published,
    this.cancelledReason,
    this.registrationRequired = false,
    this.registrationDeadline,
    this.capacity,
    this.links = const [],
    this.seriesId,
    this.attendanceSessionId,
    this.createdBy,
    this.category,
    this.organizer = '',
    this.contact = '',
    this.address = '',
    this.creatorName,
    this.phase,
    this.going,
    this.attendance,
  });

  factory EventModel.fromJson(Map<String, dynamic> json) {
    final category = json['event_categories'];
    return EventModel(
      id: (json['id'] ?? '') as String,
      choirId: (json['choir_id'] ?? '') as String,
      categoryId: json['category_id'] as String?,
      title: (json['title'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      venue: (json['venue'] ?? '') as String,
      startsAt: DateTime.parse(json['starts_at'] as String).toLocal(),
      endsAt: json['ends_at'] == null
          ? null
          : DateTime.parse(json['ends_at'] as String).toLocal(),
      status: EventStatus.fromValue(json['status']),
      cancelledReason: json['cancelled_reason'] as String?,
      registrationRequired: (json['registration_required'] ?? false) as bool,
      registrationDeadline: json['registration_deadline'] == null
          ? null
          : DateTime.parse(json['registration_deadline'] as String).toLocal(),
      capacity: json['capacity'] as int?,
      links: [
        for (final l in (json['links'] as List?) ?? const [])
          if (l is Map) EventLink.fromJson(Map<String, dynamic>.from(l)),
      ],
      seriesId: json['series_id'] as String?,
      attendanceSessionId: json['attendance_session_id'] as String?,
      createdBy: json['created_by'] as String?,
      organizer: (json['organizer'] ?? '') as String,
      contact: (json['contact'] ?? '') as String,
      address: (json['address'] ?? '') as String,
      creatorName: json['creator_name'] as String?,
      phase: json['phase'] as String?,
      going: (json['going'] as num?)?.toInt(),
      attendance: json['attendance'] is Map
          ? Map<String, dynamic>.from(json['attendance'] as Map)
          : null,
      category: category is Map
          ? EventCategory.fromJson(Map<String, dynamic>.from(category))
          : null,
    );
  }

  final String id;
  final String choirId;
  final String? categoryId;
  final String title;
  final String description;
  final String venue;
  final DateTime startsAt;
  final DateTime? endsAt;
  final EventStatus status;
  final String? cancelledReason;
  final bool registrationRequired;
  final DateTime? registrationDeadline;

  /// Null means unlimited.
  final int? capacity;
  final List<EventLink> links;
  final String? seriesId;
  final String? attendanceSessionId;
  final String? createdBy;
  final EventCategory? category;

  /// Optional organiser details; empty when not given.
  final String organizer;
  final String contact;
  final String address;

  /// Who created the event: shown as the organiser when none is named.
  final String? creatorName;

  /// upcoming, ongoing, completed, cancelled or draft, as worked out by the
  /// database from its clock. Null on events not read through the list.
  final String? phase;

  /// People who said they are going and have a place; null if not read.
  final int? going;

  /// Present, late, absent and excused counts of the linked attendance
  /// session, only for people allowed to see them.
  final Map<String, dynamic>? attendance;

  String get organizerName =>
      organizer.trim().isNotEmpty ? organizer.trim() : (creatorName ?? '');

  bool get isCancelled => status == EventStatus.cancelled;
  bool get isDraft => status == EventStatus.draft;
  bool get hasLimit => registrationRequired && capacity != null;

  /// Whether the event is over (it ended, or it started if no end is set).
  bool isPast(DateTime now) => (endsAt ?? startsAt).isBefore(now);
}

class EventRsvp {
  const EventRsvp({
    required this.id,
    required this.eventId,
    required this.userId,
    required this.response,
    required this.respondedAt,
    this.waitlisted = false,
    this.userName = '',
    this.userEmail = '',
  });

  factory EventRsvp.fromJson(Map<String, dynamic> json) {
    final user = json['users'] is Map ? json['users'] as Map : const {};
    return EventRsvp(
      id: (json['id'] ?? '') as String,
      eventId: (json['event_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      response: RsvpResponse.fromValue(json['response']) ?? RsvpResponse.maybe,
      waitlisted: (json['waitlisted'] ?? false) as bool,
      respondedAt:
          DateTime.tryParse((json['responded_at'] ?? '') as String) ??
          DateTime.now(),
      userName: (user['full_name'] ?? '') as String,
      userEmail: (user['email'] ?? '') as String,
    );
  }

  final String id;
  final String eventId;
  final String userId;
  final RsvpResponse response;
  final bool waitlisted;
  final DateTime respondedAt;
  final String userName;
  final String userEmail;
}
