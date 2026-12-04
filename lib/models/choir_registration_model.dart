/// A request to register a choir that is not in the app yet.
class ChoirRegistrationRequest {
  const ChoirRegistrationRequest({
    required this.id,
    required this.requestedBy,
    required this.choirName,
    this.acronym = '',
    this.country = '',
    this.diocese = '',
    this.parish = '',
    this.decania = '',
    this.contactPhone = '',
    this.message = '',
    this.status = 'pending',
    this.response = '',
    this.choirId,
    required this.createdAt,
    this.requesterName = '',
    this.requesterEmail = '',
  });

  factory ChoirRegistrationRequest.fromJson(Map<String, dynamic> json) {
    final user = json['users'] is Map ? json['users'] as Map : const {};
    return ChoirRegistrationRequest(
      id: (json['id'] ?? '') as String,
      requestedBy: (json['requested_by'] ?? '') as String,
      choirName: (json['choir_name'] ?? '') as String,
      acronym: (json['acronym'] ?? '') as String,
      country: (json['country'] ?? '') as String,
      diocese: (json['diocese'] ?? '') as String,
      parish: (json['parish'] ?? '') as String,
      decania: (json['decania'] ?? '') as String,
      contactPhone: (json['contact_phone'] ?? '') as String,
      message: (json['message'] ?? '') as String,
      status: (json['status'] ?? 'pending') as String,
      response: (json['response'] ?? '') as String,
      choirId: json['choir_id'] as String?,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '') as String)?.toLocal() ??
          DateTime.now(),
      requesterName: (user['full_name'] ?? '') as String,
      requesterEmail: (user['email'] ?? '') as String,
    );
  }

  final String id;
  final String requestedBy;
  final String choirName;

  /// The acronym the requester suggests; empty when they gave none.
  final String acronym;
  final String country;
  final String diocese;
  final String parish;
  final String decania;
  final String contactPhone;
  final String message;

  /// pending, approved, rejected or cancelled.
  final String status;

  /// The administrator's reason when the request was declined.
  final String response;

  /// The choir that was registered, once approved.
  final String? choirId;
  final DateTime createdAt;
  final String requesterName;
  final String requesterEmail;

  bool get isPending => status == 'pending';

  /// "Parish, Diocese, Country" with whatever was filled in.
  String get place =>
      [parish, diocese, country].where((p) => p.trim().isNotEmpty).join(', ');
}
