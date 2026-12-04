enum MemberRequestType {
  profileCorrection('profile_correction'),
  paymentCorrection('payment_correction'),
  attendanceCorrection('attendance_correction'),
  prayer('prayer'),
  welfare('welfare'),
  feedback('feedback');

  const MemberRequestType(this.value);

  /// The value stored in the database.
  final String value;

  static MemberRequestType fromValue(Object? value) => values.firstWhere(
    (t) => t.value == value,
    orElse: () => MemberRequestType.feedback,
  );
}

enum MemberRequestStatus {
  pending,
  inReview('in_review'),
  responded,
  resolved,
  rejected;

  const MemberRequestStatus([String? value]) : _value = value;

  final String? _value;

  String get value => _value ?? name;

  static MemberRequestStatus fromValue(Object? value) => values.firstWhere(
    (s) => s.value == value,
    orElse: () => MemberRequestStatus.pending,
  );
}

class MemberRequestModel {
  const MemberRequestModel({
    required this.id,
    required this.choirId,
    required this.userId,
    required this.type,
    required this.subject,
    required this.message,
    required this.status,
    required this.createdAt,
    this.refId,
    this.response,
    DateTime? handledAt,
    this.subtype,
    this.urgent = false,
    this.anonymous = false,
    this.assignedTo,
    this.userName = '',
    this.userEmail = '',
  }) : _handledAt = handledAt;

  factory MemberRequestModel.fromJson(Map<String, dynamic> json) {
    final user = json['users'] is Map ? json['users'] as Map : const {};
    return MemberRequestModel(
      id: (json['id'] ?? '') as String,
      choirId: (json['choir_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      type: MemberRequestType.fromValue(json['type']),
      subject: (json['subject'] ?? '') as String,
      message: (json['message'] ?? '') as String,
      status: MemberRequestStatus.fromValue(json['status']),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '') as String) ??
          DateTime.now(),
      refId: json['ref_id'] as String?,
      response: json['response'] as String?,
      handledAt: json['handled_at'] == null
          ? null
          : DateTime.tryParse(json['handled_at'] as String),
      subtype: json['subtype'] as String?,
      urgent: json['priority'] == 'urgent',
      anonymous: (json['is_anonymous'] ?? false) as bool,
      assignedTo: json['assigned_to'] as String?,
      userName: (user['full_name'] ?? '') as String,
      userEmail: (user['email'] ?? '') as String,
    );
  }

  final String id;
  final String choirId;
  final String userId;
  final MemberRequestType type;
  final String subject;
  final String message;
  final MemberRequestStatus status;
  final DateTime createdAt;
  final String? refId;
  final String? response;
  final DateTime? _handledAt;

  /// The kind within the type: healing, sickness, suggestion...
  final String? subtype;
  final bool urgent;

  /// The member asked for their name not to be shown on leaders' screens.
  final bool anonymous;

  /// The officer who took the case.
  final String? assignedTo;
  final String userName;
  final String userEmail;

  /// Not closed yet: the member can still follow up.
  bool get isOpen =>
      status != MemberRequestStatus.resolved &&
      status != MemberRequestStatus.rejected;

  /// Waiting for an officer to answer.
  bool get needsAction =>
      status == MemberRequestStatus.pending ||
      status == MemberRequestStatus.inReview;

  /// When the officers last answered or changed the status, if they did.
  DateTime? get handledAt => _handledAt;
}

/// One reply in a request's conversation.
class MemberRequestMessage {
  const MemberRequestMessage({
    required this.id,
    required this.requestId,
    required this.senderId,
    required this.fromStaff,
    required this.body,
    required this.createdAt,
  });

  factory MemberRequestMessage.fromJson(Map<String, dynamic> json) =>
      MemberRequestMessage(
        id: (json['id'] ?? '') as String,
        requestId: (json['request_id'] ?? '') as String,
        senderId: (json['sender_id'] ?? '') as String,
        fromStaff: (json['from_staff'] ?? false) as bool,
        body: (json['body'] ?? '') as String,
        createdAt:
            DateTime.tryParse((json['created_at'] ?? '') as String) ??
            DateTime.now(),
      );

  final String id;
  final String requestId;
  final String senderId;
  final bool fromStaff;
  final String body;
  final DateTime createdAt;
}

/// A private note leaders keep on a request. Members never see these.
class MemberRequestNote {
  const MemberRequestNote({
    required this.id,
    required this.requestId,
    required this.authorId,
    required this.body,
    required this.createdAt,
  });

  factory MemberRequestNote.fromJson(Map<String, dynamic> json) =>
      MemberRequestNote(
        id: (json['id'] ?? '') as String,
        requestId: (json['request_id'] ?? '') as String,
        authorId: (json['author_id'] ?? '') as String,
        body: (json['body'] ?? '') as String,
        createdAt:
            DateTime.tryParse((json['created_at'] ?? '') as String) ??
            DateTime.now(),
      );

  final String id;
  final String requestId;
  final String authorId;
  final String body;
  final DateTime createdAt;
}

/// The kinds a member can pick for each type of request.
const requestSubtypes = {
  MemberRequestType.prayer: [
    'healing',
    'thanksgiving',
    'family',
    'guidance',
    'other',
  ],
  MemberRequestType.welfare: [
    'sickness',
    'bereavement',
    'financial',
    'family',
    'other',
  ],
  MemberRequestType.feedback: ['suggestion', 'complaint', 'compliment'],
};

/// Most urgent first, then those nobody has answered, then newest.
List<MemberRequestModel> sortForLeaders(List<MemberRequestModel> requests) =>
    [...requests]..sort((a, b) {
      if (a.urgent != b.urgent) return a.urgent ? -1 : 1;
      if (a.needsAction != b.needsAction) return a.needsAction ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
