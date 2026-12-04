import 'dart:typed_data';

/// Post kinds. Prayer and welfare kinds are not public by default.
const postKinds = [
  'update',
  'discussion',
  'celebration',
  'achievement',
  'event_highlight',
  'media',
  'prayer',
  'welfare',
  'thanksgiving',
  'encouragement',
];

const prayerKinds = ['prayer', 'welfare', 'thanksgiving', 'encouragement'];
const reactionKinds = ['like', 'love', 'celebrate', 'support', 'pray'];
const reportReasons = [
  'inappropriate',
  'harassment',
  'spam',
  'misleading',
  'privacy',
  'other',
];

bool isPrayerKind(String kind) => prayerKinds.contains(kind);

/// Who can read a post. Prayer and welfare posts start limited to welfare
/// leaders; the author must choose to share them with the whole choir.
String defaultVisibility(String kind) =>
    isPrayerKind(kind) ? 'welfare' : 'choir';

/// The audiences a person may pick for [kind].
List<String> visibilityOptions(
  String kind, {
  required bool leader,
  required bool hasGroups,
}) => [
  'choir',
  if (leader && !isPrayerKind(kind)) 'leadership',
  if (hasGroups) 'group',
  if (isPrayerKind(kind)) ...['welfare', 'private'],
];

const maxBodyLength = 5000;
const maxTitleLength = 120;
const maxAttachmentBytes = 10 * 1024 * 1024;

const imageTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'gif': 'image/gif',
};
const documentTypes = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};

String _ext(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

/// 'image', 'document', or null when the file type is not allowed.
String? attachmentKind(String fileName) {
  final e = _ext(fileName);
  if (imageTypes.containsKey(e)) return 'image';
  if (documentTypes.containsKey(e)) return 'document';
  return null;
}

String? attachmentMime(String fileName) =>
    imageTypes[_ext(fileName)] ?? documentTypes[_ext(fileName)];

/// The translation key of why a file cannot be attached, or null if fine.
String? attachmentProblem(String fileName, int bytes) {
  if (attachmentKind(fileName) == null) return 'cmBadFileType';
  if (bytes > maxAttachmentBytes) return 'cmFileTooBig';
  if (bytes == 0) return 'cmFileEmpty';
  return null;
}

/// Why a post cannot be published, as a translation key; null when fine.
String? postProblem({
  required String kind,
  required String title,
  required String body,
  required String visibility,
  String? groupId,
  bool hasAttachment = false,
}) {
  if (title.trim().isEmpty && body.trim().isEmpty && !hasAttachment) {
    return 'cmPostEmpty';
  }
  if (title.trim().length > maxTitleLength) return 'cmTitleTooLong';
  if (body.trim().length > maxBodyLength) return 'cmBodyTooLong';
  if (visibility == 'group' && groupId == null) return 'cmPickGroup';
  return null;
}

/// A reaction tapped again removes it; a different one replaces it.
/// Returns the new reaction, or null for none.
String? nextReaction({required String? mine, required String tapped}) =>
    mine == tapped ? null : tapped;

/// New counts after [mine] becomes [next], for showing the change at once.
Map<String, int> countsAfter(
  Map<String, int> counts,
  String? mine,
  String? next,
) {
  final out = Map<String, int>.of(counts);
  if (mine != null) {
    out[mine] = ((out[mine] ?? 1) - 1).clamp(0, 1 << 30);
    if (out[mine] == 0) out.remove(mine);
  }
  if (next != null) out[next] = (out[next] ?? 0) + 1;
  return out;
}

int totalCount(Map<String, int> counts) =>
    counts.values.fold(0, (a, b) => a + b);

class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.choirId,
    required this.authorId,
    required this.authorName,
    required this.kind,
    required this.visibility,
    required this.createdAt,
    this.title = '',
    this.body = '',
    this.authorPhoto,
    this.groupId,
    this.groupName,
    this.aboutName,
    this.aboutUserId,
    this.commentsEnabled = true,
    this.mediaPath,
    this.mediaName,
    this.mediaKind,
    this.status = 'published',
    this.editedAt,
    this.reactions = const {},
    this.myReaction,
    this.commentCount = 0,
    this.iReported = false,
  });

  factory CommunityPost.fromJson(Map<String, dynamic> j) {
    final r = j['reactions'];
    return CommunityPost(
      id: '${j['id']}',
      choirId: '${j['choir_id']}',
      authorId: '${j['author_id']}',
      authorName: '${j['author_name'] ?? ''}',
      authorPhoto: j['author_photo'] as String?,
      kind: '${j['kind']}',
      title: '${j['title'] ?? ''}',
      body: '${j['body'] ?? ''}',
      visibility: '${j['visibility'] ?? 'choir'}',
      groupId: j['group_id'] as String?,
      groupName: j['group_name'] as String?,
      aboutUserId: j['about_user_id'] as String?,
      aboutName: j['about_name'] as String?,
      commentsEnabled: j['comments_enabled'] != false,
      mediaPath: j['media_path'] as String?,
      mediaName: j['media_name'] as String?,
      mediaKind: j['media_kind'] as String?,
      status: '${j['status'] ?? 'published'}',
      createdAt:
          DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
      editedAt: DateTime.tryParse('${j['edited_at'] ?? ''}')?.toLocal(),
      reactions: r is Map
          ? {for (final e in r.entries) '${e.key}': (e.value as num).toInt()}
          : const {},
      myReaction: j['my_reaction'] as String?,
      commentCount: (j['comment_count'] as num?)?.toInt() ?? 0,
      iReported: j['i_reported'] == true,
    );
  }

  final String id;
  final String choirId;
  final String authorId;
  final String authorName;
  final String? authorPhoto;
  final String kind;
  final String title;
  final String body;
  final String visibility;
  final String? groupId;
  final String? groupName;
  final String? aboutUserId;
  final String? aboutName;
  final bool commentsEnabled;
  final String? mediaPath;
  final String? mediaName;
  final String? mediaKind;
  final String status;
  final DateTime createdAt;
  final DateTime? editedAt;
  final Map<String, int> reactions;
  final String? myReaction;
  final int commentCount;
  final bool iReported;

  int get reactionTotal => totalCount(reactions);
  bool get isDraft => status == 'draft';

  CommunityPost withReaction(String? next) => CommunityPost(
    id: id,
    choirId: choirId,
    authorId: authorId,
    authorName: authorName,
    authorPhoto: authorPhoto,
    kind: kind,
    title: title,
    body: body,
    visibility: visibility,
    groupId: groupId,
    groupName: groupName,
    aboutUserId: aboutUserId,
    aboutName: aboutName,
    commentsEnabled: commentsEnabled,
    mediaPath: mediaPath,
    mediaName: mediaName,
    mediaKind: mediaKind,
    status: status,
    createdAt: createdAt,
    editedAt: editedAt,
    reactions: countsAfter(reactions, myReaction, next),
    myReaction: next,
    commentCount: commentCount,
    iReported: iReported,
  );
}

class FeedPage {
  const FeedPage({required this.rows, required this.total});

  factory FeedPage.fromJson(Map<String, dynamic> j) => FeedPage(
    rows: [
      for (final r in (j['rows'] as List? ?? const []))
        CommunityPost.fromJson(Map<String, dynamic>.from(r as Map)),
    ],
    total: (j['total'] as num?)?.toInt() ?? 0,
  );

  final List<CommunityPost> rows;
  final int total;
}

enum FeedSort { newest, oldest, reacted, commented }

extension FeedSortValue on FeedSort {
  String get value => name;
}

/// What the feed asks for. All of it goes to the database.
class FeedQuery {
  const FeedQuery({
    this.kinds,
    this.groupId,
    this.text = '',
    this.sort = FeedSort.newest,
    this.drafts = false,
    this.page = 0,
    this.pageSize = 15,
  });

  final List<String>? kinds;
  final String? groupId;
  final String text;
  final FeedSort sort;
  final bool drafts;
  final int page;
  final int pageSize;

  FeedQuery copyWith({
    Object? kinds = _keep,
    String? text,
    FeedSort? sort,
    bool? drafts,
    int? page,
  }) => FeedQuery(
    kinds: identical(kinds, _keep) ? this.kinds : kinds as List<String>?,
    groupId: groupId,
    text: text ?? this.text,
    sort: sort ?? this.sort,
    drafts: drafts ?? this.drafts,
    page: page ?? this.page,
    pageSize: pageSize,
  );

  static const _keep = Object();
}

/// The feed filters: all, discussions, celebrations (celebrations and
/// achievements), media, and events. Announcements and prayer and welfare
/// have their own tabs.
const feedFilters = <String, List<String>?>{
  'all': null,
  'discussion': ['discussion'],
  'celebration': ['celebration', 'achievement'],
  'media': ['media'],
  'event': ['event_highlight'],
  'update': ['update'],
};

/// Everything shown in the main feed leaves out prayer and welfare posts,
/// which have their own place and their own audience.
const mainFeedKinds = [
  'update',
  'discussion',
  'celebration',
  'achievement',
  'event_highlight',
  'media',
];

class CommunityComment {
  const CommunityComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.status,
    required this.createdAt,
    this.parentId,
    this.authorPhoto,
    this.body,
    this.editedAt,
    this.iReported = false,
  });

  factory CommunityComment.fromJson(Map<String, dynamic> j) => CommunityComment(
    id: '${j['id']}',
    parentId: j['parent_id'] as String?,
    authorId: '${j['author_id']}',
    authorName: '${j['author_name'] ?? ''}',
    authorPhoto: j['author_photo'] as String?,
    body: j['body'] as String?,
    status: '${j['status'] ?? 'published'}',
    createdAt:
        DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
    editedAt: DateTime.tryParse('${j['edited_at'] ?? ''}')?.toLocal(),
    iReported: j['i_reported'] == true,
  );

  final String id;
  final String? parentId;
  final String authorId;
  final String authorName;
  final String? authorPhoto;
  final String? body;
  final String status;
  final DateTime createdAt;
  final DateTime? editedAt;
  final bool iReported;

  bool get isPublished => status == 'published';
}

/// Comments in order, each top-level comment followed by its replies.
List<CommunityComment> threaded(List<CommunityComment> all) {
  final tops = [
    for (final c in all)
      if (c.parentId == null) c,
  ];
  return [
    for (final t in tops) ...[
      t,
      for (final r in all)
        if (r.parentId == t.id) r,
    ],
  ];
}

class Announcement {
  const Announcement({
    required this.id,
    required this.subject,
    required this.content,
    required this.type,
    required this.senderName,
    required this.createdAt,
    required this.isActive,
    this.pinnedAt,
    this.expiresAt,
    this.updatedAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> j) => Announcement(
    id: '${j['id']}',
    subject: '${j['subject'] ?? ''}',
    content: '${j['content'] ?? ''}',
    type: '${j['type'] ?? 'announcement'}',
    senderName: '${j['sender_name'] ?? ''}',
    createdAt:
        DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
    updatedAt: DateTime.tryParse('${j['updated_at'] ?? ''}')?.toLocal(),
    pinnedAt: DateTime.tryParse('${j['pinned_at'] ?? ''}')?.toLocal(),
    expiresAt: DateTime.tryParse('${j['expires_at'] ?? ''}')?.toLocal(),
    isActive: j['is_active'] != false,
  );

  final String id;
  final String subject;
  final String content;

  /// announcement, reminder (important) or urgent.
  final String type;
  final String senderName;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? pinnedAt;
  final DateTime? expiresAt;
  final bool isActive;

  bool get pinned => pinnedAt != null;
  String get priority => switch (type) {
    'urgent' => 'urgent',
    'reminder' => 'important',
    _ => 'normal',
  };
  bool isExpired(DateTime now) => expiresAt != null && !expiresAt!.isAfter(now);
}

class CommunityGroup {
  const CommunityGroup({
    required this.id,
    required this.name,
    required this.description,
    required this.members,
    required this.mine,
    required this.iAdmin,
  });

  factory CommunityGroup.fromJson(Map<String, dynamic> j) => CommunityGroup(
    id: '${j['id']}',
    name: '${j['name']}',
    description: '${j['description'] ?? ''}',
    members: (j['members'] as num?)?.toInt() ?? 0,
    mine: j['mine'] == true,
    iAdmin: j['i_admin'] == true,
  );

  final String id;
  final String name;
  final String description;
  final int members;
  final bool mine;
  final bool iAdmin;
}

class CommunityReport {
  const CommunityReport({
    required this.id,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.targetKind,
    required this.reporterName,
    required this.contentStatus,
    this.details,
    this.content,
    this.authorName,
    this.authorId,
    this.postId,
    this.commentId,
    this.openReports = 1,
    this.resolutionNote,
  });

  factory CommunityReport.fromJson(Map<String, dynamic> j) => CommunityReport(
    id: '${j['id']}',
    reason: '${j['reason']}',
    details: j['details'] as String?,
    status: '${j['status']}',
    createdAt:
        DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
    targetKind: '${j['target_kind']}',
    reporterName: '${j['reporter_name'] ?? ''}',
    content: j['content'] as String?,
    contentStatus: '${j['content_status'] ?? 'published'}',
    authorName: j['author_name'] as String?,
    authorId: j['author_id'] as String?,
    postId: j['post_id'] as String?,
    commentId: j['comment_id'] as String?,
    openReports: (j['open_reports'] as num?)?.toInt() ?? 1,
    resolutionNote: j['resolution_note'] as String?,
  );

  final String id;
  final String reason;
  final String? details;
  final String status;
  final DateTime createdAt;
  final String targetKind;
  final String reporterName;
  final String? content;
  final String contentStatus;
  final String? authorName;
  final String? authorId;
  final String? postId;
  final String? commentId;
  final int openReports;
  final String? resolutionNote;
}

class ModerationQueue {
  const ModerationQueue({
    required this.reports,
    required this.total,
    required this.restrictions,
    required this.log,
  });

  factory ModerationQueue.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(Object? v) => [
      for (final e in (v as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    return ModerationQueue(
      total: (j['total'] as num?)?.toInt() ?? 0,
      reports: [for (final r in list(j['rows'])) CommunityReport.fromJson(r)],
      restrictions: list(j['restrictions']),
      log: list(j['log']),
    );
  }

  final List<CommunityReport> reports;
  final int total;
  final List<Map<String, dynamic>> restrictions;
  final List<Map<String, dynamic>> log;
}

class CommunitySummary {
  const CommunitySummary({
    this.posts,
    this.announcements,
    this.contributors,
    this.comments,
    this.reports,
    this.moderation,
  });

  factory CommunitySummary.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => v is num ? v.toInt() : null;
    return CommunitySummary(
      posts: n(j['posts']),
      announcements: n(j['announcements']),
      contributors: n(j['contributors']),
      comments: n(j['comments']),
      reports: n(j['reports']),
      moderation: n(j['moderation']),
    );
  }

  final int? posts;
  final int? announcements;
  final int? contributors;
  final int? comments;
  final int? reports;
  final int? moderation;
}

/// A file picked for a post, before it is uploaded.
class PickedAttachment {
  const PickedAttachment(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
  String? get kind => attachmentKind(name);
  String? get mime => attachmentMime(name);
}

const defaultGuidelines = [
  'cmGuide1',
  'cmGuide2',
  'cmGuide3',
  'cmGuide4',
  'cmGuide5',
  'cmGuide6',
  'cmGuide7',
  'cmGuide8',
];
