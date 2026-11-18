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
    this.userName = '',
    this.userEmail = '',
  });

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
  final String userName;
  final String userEmail;

  bool get isOpen =>
      status == MemberRequestStatus.pending ||
      status == MemberRequestStatus.inReview;
}
