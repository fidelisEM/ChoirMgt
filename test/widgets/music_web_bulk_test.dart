import 'dart:convert';
import 'dart:typed_data';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/controllers/music_controller.dart';
import 'package:choir_management_system/models/web_music_search_result.dart';
import 'package:choir_management_system/screens/music/music_web_search_screen.dart';
import 'package:choir_management_system/theme/app_brightness.dart';
import 'package:choir_management_system/theme/music_library_theme.dart';
import 'package:choir_management_system/utils/web_music_bulk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/contrast_audit.dart';

WebMusicSearchResult song(String t, {bool pdf = true, bool midi = false}) =>
    WebMusicSearchResult(
      title: t,
      sourceUrl: 'https://site/$t',
      composer: 'Composer $t',
      pdfUrl: pdf ? 'https://site/$t.pdf' : null,
      midiUrl: midi ? 'https://site/$t.mid' : null,
    );

class _Music extends MusicController {
  _Music(this.results);
  final List<WebMusicSearchResult> results;
  List<List<String>> saves = [];
  List<List<String>> zips = [];
  Uint8List? zipBytes = Uint8List.fromList([1, 2, 3]);
  BulkSaveSummary? summary;
  List<String> zipNotTried = [];

  @override
  List<WebMusicSearchResult> get webSearchResults => results;
  @override
  bool get isWebSearching => false;
  @override
  String? get webSearchError => null;

  @override
  Future<BulkSaveSummary> saveWebSearchResultsBulk(
    List<WebMusicSearchResult> items, {
    void Function(int done, int total)? onProgress,
    bool Function()? cancelled,
  }) async {
    saves.add([for (final i in items) i.title]);
    for (var i = 1; i <= items.length; i++) {
      onProgress?.call(i, items.length);
    }
    return summary ??
        BulkSaveSummary(
          saved: [for (final i in items) i.title],
          alreadyThere: const [],
          failed: const [],
          notTried: const [],
        );
  }

  @override
  Future<Uint8List?> zipWebSearchResults(
    List<WebMusicSearchResult> items, {
    List<String>? failed,
    List<String>? notTried,
    void Function(int done, int total)? onProgress,
    bool Function()? cancelled,
  }) async {
    zips.add([for (final i in items) i.title]);
    notTried?.addAll(zipNotTried);
    return zipBytes;
  }
}

void main() {
  setUpAll(() async {
    mlPlainFont = true;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(
        (r) async => http.Response(jsonEncode([]), 200, request: r),
      ),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  Future<_Music> show(
    WidgetTester tester,
    List<WebMusicSearchResult> results, {
    double width = 700,
  }) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final music = _Music(results);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MusicController>.value(value: music),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: GetMaterialApp(
          theme: testTheme(),
          home: const MusicWebSearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return music;
  }

  Finder box(String title) => find.byKey(Key('mark_https://site/$title'));

  testWidgets('every result has a mark box, and marking counts them', (
    tester,
  ) async {
    await show(tester, [song('A'), song('B'), song('C')]);
    expect(find.byType(Checkbox), findsNWidgets(4)); // three songs + mark all
    expect(find.text('Mark all'), findsOneWidget);
    await tester.tap(box('A'));
    await tester.tap(box('C'));
    await tester.pump();
    expect(find.text('2 marked'), findsOneWidget);
  });

  testWidgets('mark all marks every song that has a file, and again clears', (
    tester,
  ) async {
    await show(tester, [song('A'), song('B'), song('NoFile', pdf: false)]);
    await tester.tap(find.byKey(const Key('markAll')));
    await tester.pump();
    expect(find.text('2 marked'), findsOneWidget);
    expect(tester.widget<Checkbox>(box('NoFile')).onChanged, isNull);
    await tester.tap(find.byKey(const Key('markAll')));
    await tester.pump();
    expect(find.text('Mark all'), findsOneWidget);
  });

  testWidgets('the bulk buttons need something marked', (tester) async {
    await show(tester, [song('A')]);
    ElevatedButton save() =>
        tester.widget<ElevatedButton>(find.byKey(const Key('saveMarked')));
    expect(save().onPressed, isNull);
    await tester.tap(box('A'));
    await tester.pump();
    expect(save().onPressed, isNotNull);
  });

  testWidgets('saving marked sends exactly the marked songs and reports', (
    tester,
  ) async {
    final music = await show(tester, [song('A'), song('B'), song('C')]);
    await tester.tap(box('A'));
    await tester.tap(box('C'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('saveMarked')));
    await tester.pumpAndSettle();
    expect(music.saves, [
      ['A', 'C'],
    ]);
    expect(find.text('Finished'), findsOneWidget);
    expect(find.textContaining('2 saved to the library'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    // What went in is unmarked.
    expect(find.text('Mark all'), findsOneWidget);
  });

  testWidgets('what failed stays marked so it can be tried again', (
    tester,
  ) async {
    final music = await show(tester, [song('A'), song('B')]);
    music.summary = const BulkSaveSummary(
      saved: ['A'],
      alreadyThere: [],
      failed: ['B'],
      notTried: [],
    );
    await tester.tap(find.byKey(const Key('markAll')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('saveMarked')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('1 could not be fetched or saved: B'),
      findsOneWidget,
    );
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('1 marked'), findsOneWidget);
    expect(tester.widget<Checkbox>(box('B')).value, isTrue);
    expect(tester.widget<Checkbox>(box('A')).value, isFalse);
  });

  testWidgets('the zip button fetches the marked songs and hands over a ZIP', (
    tester,
  ) async {
    String? name;
    Uint8List? got;
    final music = _Music([song('A'), song('B')]);
    tester.view.physicalSize = const Size(700, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MusicController>.value(value: music),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: GetMaterialApp(
          home: MusicWebSearchScreen(
            saveZip:
                ({
                  required dialogTitle,
                  required fileName,
                  required bytes,
                }) async {
                  name = fileName;
                  got = bytes;
                },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(box('B'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('zipMarked')));
    await tester.pumpAndSettle();
    expect(music.zips, [
      ['B'],
    ]);
    expect(name, matches(RegExp(r'^swahili-music-\d{8}\.zip$')));
    expect(got, isNotNull);
    expect(find.textContaining('1 songs in the ZIP'), findsOneWidget);
  });

  testWidgets('a stopped ZIP counts only the songs it holds', (tester) async {
    final music = _Music([song('A'), song('B'), song('C')])
      ..zipNotTried = ['B', 'C'];
    tester.view.physicalSize = const Size(700, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MusicController>.value(value: music),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: GetMaterialApp(
          home: MusicWebSearchScreen(
            saveZip:
                ({
                  required dialogTitle,
                  required fileName,
                  required bytes,
                }) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('markAll')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('zipMarked')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 songs in the ZIP'), findsOneWidget);
    expect(find.textContaining('2 not done (you stopped)'), findsOneWidget);
  });

  testWidgets('when nothing could be fetched it says so and saves nothing', (
    tester,
  ) async {
    var saved = false;
    final music = _Music([song('A')])..zipBytes = null;
    tester.view.physicalSize = const Size(700, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MusicController>.value(value: music),
          ChangeNotifierProvider(create: (_) => LanguageController()),
        ],
        child: GetMaterialApp(
          home: MusicWebSearchScreen(
            saveZip:
                ({
                  required dialogTitle,
                  required fileName,
                  required bytes,
                }) async => saved = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(box('A'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('zipMarked')));
    await tester.pumpAndSettle();
    expect(saved, isFalse);
    expect(
      find.text('None of the marked songs could be fetched.'),
      findsOneWidget,
    );
  });

  testWidgets('it fits a phone', (tester) async {
    await show(tester, [song('A', midi: true), song('B')], width: 360);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark mode: the bulk bar and cards are readable', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester, [song('A', midi: true), song('B')]);
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
