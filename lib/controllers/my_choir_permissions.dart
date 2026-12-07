import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../utils/choir_permissions.dart';
import 'choir_controller.dart';

/// What the signed-in person may do in each of their choirs, worked out from
/// the choir's admin/leader columns and their own member record.
class MyChoirPermissions extends ChangeNotifier {
  MyChoirPermissions({
    Future<List<Map<String, dynamic>>> Function(String userId)?
    fetchMemberships,
  }) : _fetchMemberships = fetchMemberships ?? _fetchFromSupabase;

  final Future<List<Map<String, dynamic>>> Function(String userId)
  _fetchMemberships;

  final Map<String, Set<ChoirPermission>> _byChoir = {};
  bool _globalAdmin = false;

  static Future<List<Map<String, dynamic>>> _fetchFromSupabase(
    String userId,
  ) async {
    final rows = await Supabase.instance.client
        .from('choir_members')
        .select('choir_id, role, metadata')
        .eq('user_id', userId)
        .eq('status', 'active');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> load(UserModel user, List<ChoirModel> choirs) async {
    final byChoir = <String, Set<ChoirPermission>>{};

    // The choir's own admin and leader can do everything in it.
    for (final choir in choirs) {
      if (choir.adminId == user.id || choir.leaderId == user.id) {
        byChoir[choir.id] = {...ChoirPermission.values};
      }
    }

    try {
      for (final row in await _fetchMemberships(user.id)) {
        final choirId = (row['choir_id'] ?? '') as String;
        if (choirId.isEmpty) continue;
        byChoir[choirId] = {
          ...?byChoir[choirId],
          ...ChoirPermissions.forRow(row),
        };
      }
    } catch (e) {
      debugPrint('Could not load choir roles: $e');
    }

    _globalAdmin = user.isAdmin;
    _byChoir
      ..clear()
      ..addAll(byChoir);
    notifyListeners();
  }

  void clear() {
    _globalAdmin = false;
    _byChoir.clear();
    notifyListeners();
  }

  /// Whether the person may do [permission] in [choirId].
  bool can(ChoirPermission permission, String? choirId) {
    if (_globalAdmin) return true;
    if (choirId == null) return false;
    return _byChoir[choirId]?.contains(permission) ?? false;
  }

  /// Whether they may do it in at least one choir.
  bool canAnywhere(ChoirPermission permission) =>
      _globalAdmin || _byChoir.values.any((p) => p.contains(permission));

  /// Whether they hold any staff right at all.
  bool get hasAnyStaffRight =>
      _globalAdmin || _byChoir.values.any((p) => p.isNotEmpty);
}

extension ChoirPermissionContext on BuildContext {
  /// Whether the signed-in person may do [permission] in the selected choir.
  bool can(ChoirPermission permission) {
    final choirId = read<ChoirController>().selectedChoir?.id;
    return read<MyChoirPermissions>().can(permission, choirId);
  }
}
