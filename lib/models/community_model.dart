class DirectoryEntry {
  const DirectoryEntry({
    required this.userId,
    required this.fullName,
    this.photoUrl,
    this.voicePart,
  });

  factory DirectoryEntry.fromJson(Map<String, dynamic> json) => DirectoryEntry(
    userId: (json['user_id'] ?? '') as String,
    fullName: (json['full_name'] ?? '') as String,
    photoUrl: json['profile_image_url'] as String?,
    voicePart: json['voice_part'] as String?,
  );

  final String userId;
  final String fullName;
  final String? photoUrl;

  /// soprano, alto, tenor or bass; null when not set.
  final String? voicePart;
}

enum GalleryStatus {
  pending,
  approved,
  rejected;

  static GalleryStatus fromValue(Object? value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => GalleryStatus.pending,
  );
}

class GalleryItem {
  const GalleryItem({
    required this.id,
    required this.choirId,
    required this.kind,
    required this.uploadedBy,
    this.album = 'General',
    this.caption = '',
    this.filePath,
    this.videoUrl,
    this.status = GalleryStatus.pending,
  });

  factory GalleryItem.fromJson(Map<String, dynamic> json) => GalleryItem(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    album: (json['album'] ?? 'General') as String,
    caption: (json['caption'] ?? '') as String,
    kind: (json['kind'] ?? 'photo') as String,
    filePath: json['file_path'] as String?,
    videoUrl: json['video_url'] as String?,
    status: GalleryStatus.fromValue(json['status']),
    uploadedBy: (json['uploaded_by'] ?? '') as String,
  );

  final String id;
  final String choirId;
  final String album;
  final String caption;

  /// photo or video
  final String kind;
  final String? filePath;
  final String? videoUrl;
  final GalleryStatus status;
  final String uploadedBy;

  bool get isPhoto => kind == 'photo';
}

class CertificateModel {
  const CertificateModel({
    required this.id,
    required this.choirId,
    required this.userId,
    required this.kind,
    required this.title,
    required this.issuedOn,
    required this.certificateNo,
    this.verifyCode = '',
    this.note = '',
    this.holderName = '',
    this.choirName = '',
    this.memberCode = '',
  });

  factory CertificateModel.fromJson(Map<String, dynamic> json) {
    final user = json['users'] is Map ? json['users'] as Map : const {};
    final choir = json['choirs'] is Map ? json['choirs'] as Map : const {};
    return CertificateModel(
      id: (json['id'] ?? '') as String,
      choirId: (json['choir_id'] ?? '') as String,
      userId: (json['user_id'] ?? '') as String,
      kind: (json['kind'] ?? 'other') as String,
      title: (json['title'] ?? '') as String,
      note: (json['note'] ?? '') as String,
      issuedOn:
          DateTime.tryParse((json['issued_on'] ?? '') as String) ??
          DateTime.now(),
      certificateNo: (json['certificate_no'] ?? '') as String,
      verifyCode: (json['verify_code'] ?? '') as String,
      holderName: (user['full_name'] ?? '') as String,
      choirName: (choir['name'] ?? '') as String,
      memberCode: (json['member_code'] ?? '') as String,
    );
  }

  final String id;
  final String choirId;
  final String userId;

  /// membership, attendance, appreciation, completion or other
  final String kind;
  final String title;
  final String note;
  final DateTime issuedOn;
  final String certificateNo;

  /// The random code in the certificate's QR code.
  final String verifyCode;
  final String holderName;
  final String choirName;

  /// The holder's member ID when the certificate was issued.
  final String memberCode;
}

const certificateKinds = [
  'membership',
  'attendance',
  'appreciation',
  'completion',
  'other',
];
