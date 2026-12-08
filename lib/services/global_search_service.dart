import 'package:flutter/foundation.dart';

import '../models/repertoire_model.dart';
import '../services/choir_directory_service.dart';
import '../services/event_service.dart';
import '../services/member_directory_service.dart';
import '../services/music_service.dart';
import '../services/project_service.dart';
import '../services/repertoire_service.dart';
import '../utils/choir_directory.dart';
import '../utils/event_directory.dart';
import '../utils/member_directory.dart';
import '../utils/project_directory.dart';

/// The parts of the app a search can find things in. Each says which
/// dashboard tab shows it.
enum SearchGroup {
  choirs(1),
  members(2),
  songs(3),
  library(3),
  events(8),
  projects(9);

  const SearchGroup(this.tab);
  final int tab;
}

/// One thing found.
class SearchHit {
  const SearchHit({
    required this.group,
    required this.title,
    this.subtitle = '',
  });

  final SearchGroup group;
  final String title;
  final String subtitle;
}

/// What a search found, by group. A group that could not be searched is
/// absent from [hits] and listed in [failed], so "nothing found" and "could
/// not look" are never confused.
class SearchResults {
  const SearchResults({this.hits = const {}, this.failed = const {}});

  final Map<SearchGroup, List<SearchHit>> hits;
  final Set<SearchGroup> failed;

  bool get isEmpty => hits.values.every((l) => l.isEmpty);
}

/// A search over what the person can see: the choir's members, events,
/// projects and songs, the shared music library and the choirs themselves.
/// Everything is read through the same permission-checked functions as the
/// screens, so a person only ever finds what they could open.
class GlobalSearchService {
  GlobalSearchService({
    Future<List<SearchHit>> Function(String choirId, String q)? members,
    Future<List<SearchHit>> Function(String choirId, String q)? events,
    Future<List<SearchHit>> Function(String choirId, String q)? projects,
    Future<List<SearchHit>> Function(String choirId, String q)? songs,
    Future<List<SearchHit>> Function(String q)? library,
    Future<List<SearchHit>> Function(String q)? choirs,
  }) : _members = members ?? _realMembers,
       _events = events ?? _realEvents,
       _projects = projects ?? _realProjects,
       _songs = songs ?? _realSongs,
       _library = library ?? _realLibrary,
       _choirs = choirs ?? _realChoirs;

  static const perGroup = 5;
  static const minLength = 2;

  final Future<List<SearchHit>> Function(String, String) _members;
  final Future<List<SearchHit>> Function(String, String) _events;
  final Future<List<SearchHit>> Function(String, String) _projects;
  final Future<List<SearchHit>> Function(String, String) _songs;
  final Future<List<SearchHit>> Function(String) _library;
  final Future<List<SearchHit>> Function(String) _choirs;

  /// Searches every group at once. [choirId] is the chosen choir, or null
  /// when there is none (then only the library and the choirs are searched).
  /// A group in [only] limits the search to what the person can open.
  Future<SearchResults> search(
    String query, {
    String? choirId,
    Set<SearchGroup>? only,
  }) async {
    final q = query.trim();
    if (q.length < minLength) return const SearchResults();
    bool wanted(SearchGroup g) => only == null || only.contains(g);

    final jobs = <SearchGroup, Future<List<SearchHit>>>{
      if (wanted(SearchGroup.choirs)) SearchGroup.choirs: _choirs(q),
      if (wanted(SearchGroup.library)) SearchGroup.library: _library(q),
      if (choirId != null) ...{
        if (wanted(SearchGroup.members))
          SearchGroup.members: _members(choirId, q),
        if (wanted(SearchGroup.events)) SearchGroup.events: _events(choirId, q),
        if (wanted(SearchGroup.projects))
          SearchGroup.projects: _projects(choirId, q),
        if (wanted(SearchGroup.songs)) SearchGroup.songs: _songs(choirId, q),
      },
    };
    final hits = <SearchGroup, List<SearchHit>>{};
    final failed = <SearchGroup>{};
    await Future.wait([
      for (final e in jobs.entries)
        e.value
            .then((list) => hits[e.key] = list.take(perGroup).toList())
            .catchError((Object err) {
              debugPrint('Search: ${e.key.name}: $err');
              failed.add(e.key);
              return <SearchHit>[];
            }),
    ]);
    return SearchResults(hits: hits, failed: failed);
  }

  /// Songs of the choir's own list whose title or composer contains [q],
  /// archived ones left out. Plain text, any case.
  @visibleForTesting
  static List<ChoirSong> matchSongs(List<ChoirSong> songs, String q) {
    final needle = q.trim().toLowerCase();
    return [
      for (final s in songs)
        if (!s.archived &&
            ('${s.title} ${s.composer}'.toLowerCase().contains(needle)))
          s,
    ];
  }

  // ------------------------------------------------------------ real reads
  static Future<List<SearchHit>> _realMembers(String choirId, String q) async {
    final page = await MemberDirectoryService().page(
      choirId,
      MemberQuery(text: q, pageSize: perGroup),
    );
    return [
      for (final r in page.rows)
        SearchHit(
          group: SearchGroup.members,
          title: r.name,
          subtitle: r.memberId,
        ),
    ];
  }

  static Future<List<SearchHit>> _realEvents(String choirId, String q) async {
    final page = await EventService().page(
      choirId,
      EventQuery(text: q, pageSize: perGroup),
    );
    return [
      for (final e in page.rows)
        SearchHit(
          group: SearchGroup.events,
          title: e.title,
          subtitle:
              '${e.startsAt.year}-${e.startsAt.month.toString().padLeft(2, '0')}-${e.startsAt.day.toString().padLeft(2, '0')}',
        ),
    ];
  }

  static Future<List<SearchHit>> _realProjects(String choirId, String q) async {
    final page = await ProjectService().page(
      choirId,
      ProjectQuery(text: q, pageSize: perGroup),
    );
    return [
      for (final p in page.rows)
        SearchHit(group: SearchGroup.projects, title: p.title),
    ];
  }

  static Future<List<SearchHit>> _realSongs(String choirId, String q) async {
    final songs = await RepertoireService().songs(choirId);
    return [
      for (final s in matchSongs(songs, q))
        SearchHit(
          group: SearchGroup.songs,
          title: s.title,
          subtitle: s.composer,
        ),
    ];
  }

  static Future<List<SearchHit>> _realLibrary(String q) async {
    final songs = await MusicService().searchMusic(q);
    return [
      for (final m in songs)
        SearchHit(
          group: SearchGroup.library,
          title: m.title,
          subtitle: m.composer.isNotEmpty ? m.composer : m.artist,
        ),
    ];
  }

  static Future<List<SearchHit>> _realChoirs(String q) async {
    final page = await ChoirDirectoryService().search(
      query: q,
      filter: ChoirFilter.all,
      size: perGroup,
    );
    return [
      for (final c in page.choirs)
        SearchHit(
          group: SearchGroup.choirs,
          title: c.name,
          subtitle: c.parish ?? '',
        ),
    ];
  }
}
