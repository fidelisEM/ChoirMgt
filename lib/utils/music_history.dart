/// One line of a song's or programme's history.
class MusicHistoryEntry {
  const MusicHistoryEntry({
    required this.id,
    required this.title,
    required this.action,
    required this.createdAt,
    this.reason,
    this.actorName,
  });

  final String id;
  final String title;

  /// added, edited, archived, restored or parts_changed.
  final String action;
  final String? reason;
  final String? actorName;
  final DateTime createdAt;

  factory MusicHistoryEntry.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final reason = (json['reason'] as String?)?.trim();
    return MusicHistoryEntry(
      id: '${json['id']}',
      title: '${json['title'] ?? ''}',
      action: '${json['action'] ?? ''}',
      reason: reason == null || reason.isEmpty ? null : reason,
      actorName: actor is Map ? actor['full_name'] as String? : null,
      createdAt:
          DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// The translation key for the words of [action].
String musicActionKey(String action) => switch (action) {
  'added' => 'muActionAdded',
  'edited' => 'muActionEdited',
  'archived' => 'muActionArchived',
  'restored' => 'muActionRestored',
  'parts_changed' => 'muActionParts',
  _ => 'muActionEdited',
};
