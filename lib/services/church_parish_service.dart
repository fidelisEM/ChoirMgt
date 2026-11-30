import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The parishes the app has learned from registered choirs (migration 043),
/// for a country and diocese. Empty when there are none, or when it cannot be
/// read.
class ChurchParishService {
  Future<List<String>> forDiocese(String country, String diocese) async {
    try {
      final rows = await Supabase.instance.client
          .from('church_parishes')
          .select('name')
          .eq('country', country.trim())
          .eq('diocese', diocese.trim())
          .order('name');
      return [for (final r in rows) (r['name'] ?? '') as String]
        ..removeWhere((n) => n.trim().isEmpty);
    } catch (e) {
      debugPrint('Could not read the known parishes: $e');
      return [];
    }
  }
}
