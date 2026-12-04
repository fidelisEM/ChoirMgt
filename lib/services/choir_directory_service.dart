import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/choir_model.dart';
import '../utils/choir_directory.dart';
import '../utils/paged_query.dart';

/// One page of choirs, and whether there are more after it.
class ChoirPage {
  const ChoirPage(this.choirs, {required this.hasMore});

  final List<ChoirModel> choirs;
  final bool hasMore;
}

/// The choirs a person belongs to and has asked to join.
class ChoirRelations {
  const ChoirRelations({
    this.memberOf = const {},
    this.roles = const {},
    this.pending = const {},
    this.managed = const {},
  });

  /// Choirs they are an active member of.
  final Set<String> memberOf;

  /// Their roles in each of those choirs.
  final Map<String, List<String>> roles;

  /// Choir id to the id of the request they are waiting on.
  final Map<String, String> pending;

  /// Choirs they run or may manage. They need not be a member of these: a
  /// leader or an account Admin looks after choirs without belonging to them.
  final Set<String> managed;

  ChoirRelations withManaged(Set<String> managed) => ChoirRelations(
    memberOf: memberOf,
    roles: roles,
    pending: pending,
    managed: managed,
  );
}

/// Dioceses and the parishes known in each, for the filters.
class ChoirFacets {
  const ChoirFacets(this.parishesByDiocese);

  final Map<String, Set<String>> parishesByDiocese;

  List<String> get dioceses => parishesByDiocese.keys.toList()..sort();

  /// The parishes of [diocese], or all of them when none is chosen.
  List<String> parishes(String? diocese) {
    final set = diocese == null
        ? {for (final p in parishesByDiocese.values) ...p}
        : (parishesByDiocese[diocese] ?? const <String>{});
    return set.toList()..sort();
  }
}

/// Finds choirs for the Choirs screen. The database does the searching,
/// filtering and paging, so every choir can be found, not just those already
/// on the screen. Anyone signed in may browse choirs (migration 007); what
/// they can learn about a choir's members is limited elsewhere.
class ChoirDirectoryService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const pageSize = 20;

  /// Choirs matching [query] and [filter], [pageSize] at a time. Switched-off
  /// choirs appear only under [ChoirFilter.mine], for people who belong to
  /// them. A filter that can match nothing (My choirs when they belong to none)
  /// returns an empty page without asking.
  Future<ChoirPage> search({
    String query = '',
    ChoirFilter filter = ChoirFilter.all,
    String? diocese,
    String? parish,
    ChoirRelations relations = const ChoirRelations(),
    int page = 0,
    int size = pageSize,
  }) async {
    final mine = relations.memberOf;
    final waiting = relations.pending.keys.toSet();
    final managed = relations.managed;
    if (filter == ChoirFilter.mine && mine.isEmpty) {
      return const ChoirPage([], hasMore: false);
    }
    if (filter == ChoirFilter.managed && managed.isEmpty) {
      return const ChoirPage([], hasMore: false);
    }
    if (filter == ChoirFilter.pending && waiting.isEmpty) {
      return const ChoirPage([], hasMore: false);
    }

    var q = _supabase.from('choirs').select();
    // Switched-off choirs show only to the people they belong to or run.
    if (filter != ChoirFilter.mine && filter != ChoirFilter.managed) {
      q = q.eq('is_active', true);
    }
    switch (filter) {
      case ChoirFilter.mine:
        q = q.inFilter('id', mine.toList());
      case ChoirFilter.managed:
        q = q.inFilter('id', managed.toList());
      case ChoirFilter.pending:
        q = q.inFilter('id', waiting.toList());
      case ChoirFilter.available:
        final out = {...mine, ...waiting, ...managed};
        if (out.isNotEmpty) q = q.not('id', 'in', '(${out.join(',')})');
      case ChoirFilter.all:
        break;
    }
    if (diocese != null && diocese.isNotEmpty) q = q.eq('diocese', diocese);
    if (parish != null && parish.isNotEmpty) q = q.eq('parish', parish);
    final search = choirSearchFilter(query);
    if (search != null) q = q.or(search);

    final from = page * size;
    // One more than a page, to know whether there is a next one.
    final rows = await q.order('name').order('id').range(from, from + size);
    final choirs = [
      for (final r in rows.take(size))
        ChoirModel.fromJson(Map<String, dynamic>.from(r)),
    ];
    return ChoirPage(choirs, hasMore: rows.length > size);
  }

  /// How many choirs are registered and active. Null when it cannot be read.
  Future<int?> totalActive() async {
    try {
      return await _supabase.from('choirs').count().eq('is_active', true);
    } catch (e) {
      debugPrint('Choir directory: total: $e');
      return null;
    }
  }

  /// The places choirs are in, for the filters. Empty when it cannot be read.
  Future<ChoirFacets> facets() async {
    try {
      final rows = await fetchAllRows(
        (from, to) => _supabase
            .from('choirs')
            .select('id, diocese, parish')
            .eq('is_active', true)
            .order('id')
            .range(from, to),
      );
      return facetsFromRows(rows);
    } catch (e) {
      debugPrint('Choir directory: facets: $e');
      return const ChoirFacets({});
    }
  }

  @visibleForTesting
  static ChoirFacets facetsFromRows(List<Map<String, dynamic>> rows) {
    final out = <String, Set<String>>{};
    for (final r in rows) {
      final diocese = '${r['diocese'] ?? ''}'.trim();
      if (diocese.isEmpty) continue;
      final parish = '${r['parish'] ?? ''}'.trim();
      (out[diocese] ??= <String>{}).addAll(parish.isEmpty ? [] : [parish]);
    }
    return ChoirFacets(out);
  }

  /// The choirs [userId] is in and the requests they are waiting on.
  Future<ChoirRelations> relations(String userId) async {
    final results = await Future.wait([
      _supabase
          .from('choir_members')
          .select('choir_id, role, status, metadata')
          .eq('user_id', userId),
      _supabase
          .from('choir_join_requests')
          .select('id, choir_id')
          .eq('user_id', userId)
          .eq('status', 'pending'),
    ]);
    return relationsFromRows(results[0], results[1]);
  }

  @visibleForTesting
  static ChoirRelations relationsFromRows(
    List<dynamic> memberRows,
    List<dynamic> requestRows,
  ) {
    final memberOf = <String>{};
    final roles = <String, List<String>>{};
    for (final r in memberRows) {
      if (r is! Map || '${r['status']}' != 'active') continue;
      final id = '${r['choir_id']}';
      memberOf.add(id);
      final list = roles[id] ??= <String>[];
      list.add('${r['role']}');
      final extra = r['metadata'] is Map
          ? (r['metadata'] as Map)['extra_roles']
          : null;
      if (extra is List) list.addAll(extra.map((e) => '$e'));
    }
    return ChoirRelations(
      memberOf: memberOf,
      roles: roles,
      pending: {
        for (final r in requestRows)
          if (r is Map) '${r['choir_id']}': '${r['id']}',
      },
    );
  }
}
