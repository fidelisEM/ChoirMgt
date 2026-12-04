import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Which answers a member has already looked at, so the app can tell them
/// when a request has a new response or a new status.
class RequestUpdates {
  const RequestUpdates._();

  static const _key = 'seen_request_updates';

  /// Requests whose officer answer or status changed after the member last
  /// opened them. A request never opened counts once it has an answer.
  static List<MemberRequestModel> unseen(
    List<MemberRequestModel> requests,
    Map<String, DateTime> seen,
  ) => [
    for (final request in requests)
      if (request.handledAt != null &&
          (seen[request.id] == null ||
              request.handledAt!.isAfter(seen[request.id]!)))
        request,
  ];

  static Future<Map<String, DateTime>> loadSeen() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const [];
    final seen = <String, DateTime>{};
    for (final entry in raw) {
      final split = entry.indexOf('|');
      if (split < 0) continue;
      final at = DateTime.tryParse(entry.substring(split + 1));
      if (at != null) seen[entry.substring(0, split)] = at;
    }
    return seen;
  }

  /// Remember that the member has now read [request] as it stands.
  static Future<void> markSeen(MemberRequestModel request) async {
    final at = request.handledAt;
    if (at == null) return;
    final seen = await loadSeen();
    seen[request.id] = at;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [
      for (final e in seen.entries) '${e.key}|${e.value.toIso8601String()}',
    ]);
  }
}
