import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/repertoire_model.dart';
import 'package:choir_management_system/screens/home/global_search_screen.dart';
import 'package:choir_management_system/services/global_search_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

SearchHit hit(SearchGroup g, String t, [String s = '']) =>
    SearchHit(group: g, title: t, subtitle: s);

GlobalSearchService fake({List<String>? calls, bool failEvents = false}) =>
    GlobalSearchService(
      members: (c, q) async {
        calls?.add('members:$c:$q');
        return [hit(SearchGroup.members, 'Joy Mushi', 'KTB-001')];
      },
      events: (c, q) async {
        calls?.add('events:$c:$q');
        if (failEvents) throw Exception('down');
        return [hit(SearchGroup.events, 'Joy rehearsal', '2026-12-10')];
      },
      projects: (c, q) async {
        calls?.add('projects:$c:$q');
        return [];
      },
      songs: (c, q) async {
        calls?.add('songs:$c:$q');
        return [hit(SearchGroup.songs, 'Joyful hymn', 'Composer')];
      },
      library: (q) async {
        calls?.add('library:$q');
        return [for (var i = 0; i < 9; i++) hit(SearchGroup.library, 'Lib $i')];
      },
      choirs: (q) async {
        calls?.add('choirs:$q');
        return [hit(SearchGroup.choirs, 'Joy Choir')];
      },
    );

void main() {
  group('the search', () {
    test('a short or blank query searches nothing', () async {
      final calls = <String>[];
      final r = await fake(calls: calls).search(' j ', choirId: 'c1');
      expect(r.isEmpty, isTrue);
      expect(calls, isEmpty);
    });

    test('with a choir it searches every group, trimmed', () async {
      final calls = <String>[];
      final r = await fake(calls: calls).search(' joy ', choirId: 'c1');
      expect(calls, hasLength(6));
      expect(calls, contains('members:c1:joy'));
      expect(r.hits[SearchGroup.members]!.single.title, 'Joy Mushi');
      expect(r.hits[SearchGroup.events]!.single.subtitle, '2026-12-10');
      expect(r.isEmpty, isFalse);
    });

    test(
      'with no choir only the library and the choirs are searched',
      () async {
        final calls = <String>[];
        await fake(calls: calls).search('joy');
        expect(calls.toSet(), {'library:joy', 'choirs:joy'});
      },
    );

    test('each group is limited to a handful', () async {
      final r = await fake().search('joy', choirId: 'c1');
      expect(
        r.hits[SearchGroup.library],
        hasLength(GlobalSearchService.perGroup),
      );
    });

    test(
      'a group that fails is reported, not hidden as "nothing found"',
      () async {
        final r = await fake(failEvents: true).search('joy', choirId: 'c1');
        expect(r.failed, {SearchGroup.events});
        expect(r.hits.containsKey(SearchGroup.events), isFalse);
        expect(r.hits[SearchGroup.members], isNotEmpty);
      },
    );

    test('only the parts the person can open are searched', () async {
      final calls = <String>[];
      await fake(calls: calls).search(
        'joy',
        choirId: 'c1',
        only: {SearchGroup.members, SearchGroup.events},
      );
      expect(calls.map((c) => c.split(':').first).toSet(), {
        'members',
        'events',
      });
    });

    test('songs match title or composer, any case, archived left out', () {
      ChoirSong song(
        String id,
        String title, {
        String composer = '',
        bool archived = false,
      }) => ChoirSong(
        id: id,
        choirId: 'c1',
        title: title,
        composer: composer,
        archived: archived,
      );
      final found = GlobalSearchService.matchSongs([
        song('1', 'Ave Maria', composer: 'Schubert'),
        song('2', 'Gloria', composer: 'AVE Composer'),
        song('3', 'Ave retired', archived: true),
        song('4', 'Sanctus'),
      ], 'ave');
      expect(found.map((s) => s.id), ['1', '2']);
    });

    test('every group points at a dashboard tab', () {
      expect(SearchGroup.members.tab, 2);
      expect(SearchGroup.events.tab, 8);
      expect(SearchGroup.projects.tab, 9);
      expect(SearchGroup.songs.tab, 3);
      expect(SearchGroup.choirs.tab, 1);
    });
  });

  group('the page', () {
    Future<void> show(
      WidgetTester tester, {
      String query = '',
      GlobalSearchService? service,
      Set<int>? allowed,
      void Function(int)? onOpen,
      String? choir = 'c1',
      double width = 1000,
    }) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => LanguageController(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => GlobalSearchScreen(
                      initialQuery: query,
                      onOpenTab: onOpen ?? (_) {},
                      allowedTabs: allowed,
                      service: service ?? fake(),
                      choirId: choir,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('what was typed in the header is searched at once', (
      tester,
    ) async {
      await show(tester, query: 'joy');
      await tester.pumpAndSettle();
      expect(find.text('Joy Mushi'), findsOneWidget);
      expect(find.text('Joy rehearsal'), findsOneWidget);
      expect(find.text('Members'), findsOneWidget);
      expect(find.text('Events'), findsOneWidget);
    });

    testWidgets('typing more searches again after a short pause', (
      tester,
    ) async {
      final calls = <String>[];
      await show(tester, service: fake(calls: calls));
      expect(find.text('Type at least 2 letters to search.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('globalSearchField')), 'jo');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(calls.any((c) => c == 'members:c1:jo'), isTrue);
      expect(find.text('Joy Mushi'), findsOneWidget);
    });

    testWidgets('nothing found says so', (tester) async {
      final empty = GlobalSearchService(
        members: (c, q) async => [],
        events: (c, q) async => [],
        projects: (c, q) async => [],
        songs: (c, q) async => [],
        library: (q) async => [],
        choirs: (q) async => [],
      );
      await show(tester, query: 'zzz', service: empty);
      expect(find.text('Nothing found.'), findsOneWidget);
    });

    testWidgets('a group that could not be searched is named', (tester) async {
      await show(tester, query: 'joy', service: fake(failEvents: true));
      expect(find.textContaining('could not be searched'), findsOneWidget);
      expect(find.text('Joy Mushi'), findsOneWidget);
    });

    testWidgets('tapping a result opens its part of the app', (tester) async {
      int? opened;
      await show(tester, query: 'joy', onOpen: (t) => opened = t);
      await tester.tap(find.text('Joy rehearsal'));
      await tester.pumpAndSettle();
      expect(opened, 8);
      expect(find.byKey(const Key('globalSearchField')), findsNothing);
    });

    testWidgets('it fits and works on a phone', (tester) async {
      await show(tester, query: 'joy', width: 360);
      expect(tester.takeException(), isNull);
      expect(find.text('Joy Mushi'), findsOneWidget);
      expect(find.text('Joy rehearsal'), findsOneWidget);
    });

    testWidgets('parts the person cannot open are not searched', (
      tester,
    ) async {
      await show(tester, query: 'joy', allowed: {2});
      expect(find.text('Joy Mushi'), findsOneWidget);
      expect(find.text('Joy rehearsal'), findsNothing);
      expect(find.text('Joy Choir'), findsNothing);
    });
  });
}
