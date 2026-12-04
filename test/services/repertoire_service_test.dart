import 'dart:convert';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/models/repertoire_model.dart';
import 'package:choir_management_system/services/repertoire_service.dart';
import 'package:choir_management_system/utils/music_history.dart';
import 'package:choir_management_system/widgets/music_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final requests = <http.Request>[];
  String? failWith;
  Object rpcAnswer = 2;

  Future<http.Response> server(http.Request r) async {
    requests.add(r);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (failWith != null) {
      return reply({'message': failWith, 'code': 'P0001'}, 400);
    }
    final path = r.url.path;
    if (path.contains('/rpc/')) return reply(rpcAnswer);
    if (path.endsWith('/music_history')) {
      return reply([
        {
          'id': 'h2',
          'title': 'Ave Maria',
          'action': 'archived',
          'reason': 'Replaced by a new arrangement',
          'created_at': '2026-12-03T10:00:00Z',
          'actor': {'full_name': 'Secretary'},
        },
        {
          'id': 'h1',
          'title': 'Ave Maria',
          'action': 'added',
          'reason': null,
          'created_at': '2026-12-01T10:00:00Z',
          'actor': null,
        },
      ]);
    }
    return reply([]);
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(() {
    requests.clear();
    failWith = null;
    rpcAnswer = 2;
  });

  Map body(http.Request r) => jsonDecode(r.body) as Map;

  test(
    'archiving songs is one request with the reason, never a delete',
    () async {
      final n = await RepertoireService().archiveSongs([
        's1',
        's2',
      ], reason: 'Not sung any more');
      expect(n, 2);
      expect(requests, hasLength(1));
      final r = requests.single;
      expect(r.url.path, endsWith('/rpc/set_songs_archived'));
      expect(body(r)['p_ids'], ['s1', 's2']);
      expect(body(r)['p_archived'], true);
      expect(body(r)['p_reason'], 'Not sung any more');
      expect(requests.where((q) => q.method == 'DELETE'), isEmpty);
    },
  );

  test('a refusal archives nothing and says so with zero', () async {
    failWith = 'Say why it is being archived';
    expect(await RepertoireService().archiveSongs(['s1']), 0);
    expect(await RepertoireService().setArchived('s1', true), isFalse);
  });

  test('restoring a song needs no reason', () async {
    rpcAnswer = 1;
    expect(await RepertoireService().setArchived('s1', false), isTrue);
    expect(body(requests.single)['p_archived'], false);
  });

  test('no songs chosen makes no request', () async {
    expect(await RepertoireService().archiveSongs([]), 0);
    expect(requests, isEmpty);
  });

  test(
    'a programme is archived with a reason through the database function',
    () async {
      rpcAnswer = true;
      final ok = await RepertoireService().archiveProgramme(
        'p1',
        reason: 'Cancelled service',
      );
      expect(ok, isTrue);
      final r = requests.single;
      expect(r.url.path, endsWith('/rpc/set_programme_archived'));
      expect(body(r), {
        'p_id': 'p1',
        'p_archived': true,
        'p_reason': 'Cancelled service',
      });
      failWith = 'You cannot manage this music';
      expect(
        await RepertoireService().archiveProgramme('p1', reason: 'x'),
        isFalse,
      );
    },
  );

  test('the programme list leaves archived ones out', () async {
    await RepertoireService().programmes('c1');
    final q = requests.single.url.queryParameters;
    expect(q['archived'], 'eq.false');
    expect(q['choir_id'], 'eq.c1');
  });

  test(
    'parts are saved in one request, in order, with no delete first',
    () async {
      final items = [
        const ProgrammeItem(
          id: 'a',
          programmeId: 'p1',
          position: 0,
          part: 'entrance',
          songs: [ProgrammeSong(songId: 's1', title: ' Ave ', composer: 'X')],
          leader: ' Joy ',
        ),
        const ProgrammeItem(
          id: 'b',
          programmeId: 'p1',
          position: 1,
          part: 'gloria',
        ),
      ];
      expect(await RepertoireService().saveItems('p1', items), isTrue);
      expect(requests, hasLength(1));
      final r = requests.single;
      expect(r.url.path, endsWith('/rpc/save_programme_items'));
      final sent = body(r)['p_items'] as List;
      expect(sent.map((i) => i['part']), ['entrance', 'gloria']);
      expect(sent[0]['song_title'], 'Ave');
      expect(sent[0]['leader'], 'Joy');
      expect(sent[1]['song_id'], isNull);
      expect(requests.where((q) => q.method == 'DELETE'), isEmpty);
    },
  );

  test(
    'a failed save reports false and leaves the decision to the database',
    () async {
      failWith = 'down';
      expect(await RepertoireService().saveItems('p1', const []), isFalse);
      // One request only: nothing was cleared first.
      expect(requests, hasLength(1));
    },
  );

  test('the history is read newest first with who and why', () async {
    final rows = await RepertoireService().history('s1');
    expect(requests.single.url.queryParameters['ref_id'], 'eq.s1');
    expect(
      requests.single.url.queryParameters['order'],
      startsWith('created_at.desc'),
    );
    expect(rows.map((e) => e.action), ['archived', 'added']);
    expect(rows.first.actorName, 'Secretary');
    expect(rows.first.reason, 'Replaced by a new arrangement');
    expect(rows.last.actorName, isNull);
    expect(rows.last.reason, isNull);
  });

  test('each kind of history entry has its own words', () {
    final keys = [
      'added',
      'edited',
      'archived',
      'restored',
      'parts_changed',
    ].map(musicActionKey).toSet();
    expect(keys, hasLength(5));
    expect(musicActionKey('something new'), 'muActionEdited');
  });

  group('the reason dialog', () {
    Future<void> open(WidgetTester tester, void Function(String?) done) async {
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => LanguageController(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    done(await askMusicReason(context, title: 'Archive?')),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
    }

    testWidgets('archiving is not possible without a reason', (tester) async {
      String? result = 'unset';
      await open(tester, (v) => result = v);
      FilledButton button() =>
          tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button().onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(button().onPressed, isNull);
      await tester.enterText(find.byType(TextField), ' Not sung ');
      await tester.pump();
      expect(button().onPressed, isNotNull);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(result, 'Not sung');
    });

    testWidgets('cancelling gives nothing back', (tester) async {
      String? result = 'unset';
      await open(tester, (v) => result = v);
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
      expect(result, isNull);
    });
  });
}
