enum JoinRequestStatus { pending, approved, rejected, cancelled }

class JoinRequestModel {
  const JoinRequestModel({
    required this.id,
    required this.choirId,
    required this.userId,
    required this.status,
    required this.createdAt,
    this.message,
    this.reviewedBy,
    this.reviewedAt,
    this.response,
    this.userName = '',
    this.userEmail = '',
    this.userPhone = '',
    this.choirName = '',
  });

  factory JoinRequestModel.fromJson(Map<String, dynamic> json) {
    final user = json['users'] is Map ? json['users'] as Map : const {};
    final choir = json['choirs'] is Map ? json['choirs'] as Map : const {};
    return JoinRequestModel(
      id: (json['id'] ?? '') as String,
      choirId: (json['choir_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      status: JoinRequestStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => JoinRequestStatus.pending,
      ),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '') as String) ??
          DateTime.now(),
      message: json['message'] as String?,
      reviewedBy: json['reviewed_by'] as String?,
      reviewedAt: json['reviewed_at'] == null
          ? null
          : DateTime.tryParse(json['reviewed_at'] as String),
      response: json['response'] as String?,
      userName: (user['full_name'] ?? '') as String,
      userEmail: (user['email'] ?? '') as String,
      userPhone: (user['phone_number'] ?? '') as String,
      choirName: (choir['name'] ?? '') as String,
    );
  }

  final String id;
  final String choirId;
  final String userId;
  final JoinRequestStatus status;
  final DateTime createdAt;
  final String? message;
  final String? reviewedBy;
  final DateTime? reviewedAt;

  /// Why it was rejected, if the reviewer said.
  final String? response;
  final String userName;
  final String userEmail;
  final String userPhone;
  final String choirName;

  bool get isPending => status == JoinRequestStatus.pending;
}
