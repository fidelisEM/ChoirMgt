import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/notification_preferences.dart';

/// Which kinds of in-app notification the signed-in person receives. The
/// choice is applied by the database when a notification is written, so it
/// holds on every device.
class NotificationPreferencesService {
  NotificationPreferencesService({String? Function()? currentUserId})
    : _currentUserId =
          currentUserId ??
          (() => Supabase.instance.client.auth.currentUser?.id);

  final SupabaseClient _supabase = Supabase.instance.client;
  final String? Function() _currentUserId;

  /// Every category with its state; a category never saved is on. Null when
  /// the saved choices could not be read, so the screen can say so rather
  /// than show everything as on.
  Future<Map<String, bool>?> load() async {
    try {
      final rows = await _supabase
          .from('notification_preferences')
          .select('category, enabled');
      return withDefaults({
        for (final r in rows) '${r['category']}': r['enabled'] != false,
      });
    } catch (e) {
      debugPrint('Could not load the notification choices: $e');
      return null;
    }
  }

  Future<bool> set(String category, bool enabled) async {
    final me = _currentUserId();
    if (me == null) return false;
    try {
      await _supabase.from('notification_preferences').upsert({
        'user_id': me,
        'category': category,
        'enabled': enabled,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('Could not save the notification choice: $e');
      return false;
    }
  }
}
