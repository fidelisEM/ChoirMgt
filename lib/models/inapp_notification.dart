/// One in-app notification, written by the database when something happens.
class AppNotification {
  const AppNotification({
    required this.id,
    this.choirId,
    required this.kind,
    this.title = '',
    this.body = '',
    this.refId,
    required this.createdAt,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: (json['id'] ?? '') as String,
        choirId: json['choir_id'] as String?,
        kind: (json['kind'] ?? '') as String,
        title: (json['title'] ?? '') as String,
        body: (json['body'] ?? '') as String,
        refId: json['ref_id'] as String?,
        createdAt:
            DateTime.tryParse(
              (json['created_at'] ?? '') as String,
            )?.toLocal() ??
            DateTime.now(),
        readAt: DateTime.tryParse((json['read_at'] ?? '') as String? ?? ''),
      );

  final String id;
  final String? choirId;

  /// What happened: join_request, member_request, event, programme...
  final String kind;

  /// English wording from the database, used when the app has no translation.
  final String title;
  final String body;
  final String? refId;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get isRead => readAt != null;

  AppNotification markedRead() => AppNotification(
    id: id,
    choirId: choirId,
    kind: kind,
    title: title,
    body: body,
    refId: refId,
    createdAt: createdAt,
    readAt: readAt ?? DateTime.now(),
  );
}
