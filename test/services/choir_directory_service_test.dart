import 'dart:convert';

import 'package:choir_management_system/services/choir_directory_service.dart';
import 'package:choir_management_system/utils/choir_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> choirRow(int i, {String diocese = 'Moshi'}) => {
  'id': 'c$i',
  'name': 'Choir ${i.toString().padLeft(2, '0')}',
  'description': '',
  'leader_id': 'u',
  'admin_id': 'u',
  'created_at': '2026-01-01T00:00:00Z',
  'is_active': true,
  'member_count': i,
  'diocese': diocese,
  'parish': 'Parish ${i % 3}',
};

void main() {
  final asked = <http.Request>[];
  var rows = <Map<String, dynamic>>[];
  var failing = false;

  Future<http.Response> server(http.Request request) async {
    asked.add(request);
    if (failing)
      return http.Response('{"message":"down"}', 500, request: request);
    final q = request.url.queryParameters;
    final offset = int.parse(q['offset'] ?? '0');
    final limit = int.parse(q['limit'] ?? '1000');
    final body = request.url.path.endsWith('/choirs')
        ? rows.skip(offset).take(limit).toList()
        : <Map<String, dynamic>>[];
    return http.Response(
      request.method == 'HEAD' ? '' : jsonEncode(body),
      200,
      request: request,
      headers: {
        'content-type': 'application/json',
        'content-range': '0-0/${rows.length}',
      },
    );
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
    asked.clear();
    failing = false;
    rows = [for (var i = 0; i < 45; i++) choirRow(i)];
  });

  final service = ChoirDirectoryService();
  Map<String, String> lastQuery() => asked.last.url.queryParameters;

  group('search is done by the database', () {
    test('a page at a time, and says when there is another', () async {
      final first = await service.search();
      expect(first.choirs.length, ChoirDirectoryService.pageSize);
      expect(first.hasMore, isTrue);
      expect(lastQuery()['offset'], '0');
      expect(lastQuery()['limit'], '${ChoirDirectoryService.pageSize + 1}');

      final last = await service.search(page: 2);
      expect(lastQuery()['offset'], '40');
      expect(last.choirs.length, 5);
      expect(last.hasMore, isFalse);
    });

    test('the text goes to the database as one filter', () async {
      await service.search(query: 'Gaspar');
      final or = lastQuery()['or']!;
      for (final column in [
        'name',
        'acronym',
        'parish',
        'diocese',
        'location',
      ]) {
        expect(or, contains('$column.ilike.*Gaspar*'));
      }
    });

    test('only active choirs are browsed, ordered by name', () async {
      await service.search();
      expect(lastQuery()['is_active'], 'eq.true');
      expect(lastQuery()['order'], contains('name'));
    });

    test('diocese and parish are filters in the database', () async {
      await service.search(diocese: 'Moshi', parish: 'Parish 1');
      expect(lastQuery()['diocese'], 'eq.Moshi');
      expect(lastQuery()['parish'], 'eq.Parish 1');
    });
  });

  group('the membership filters', () {
    const relations = ChoirRelations(
      memberOf: {'c1', 'c2'},
      pending: {'c3': 'r3'},
    );

    test(
      'My choirs asks for exactly those, switched-off ones included',
      () async {
        await service.search(filter: ChoirFilter.mine, relations: relations);
        expect(lastQuery()['id'], contains('in.('));
        expect(lastQuery()['id'], allOf(contains('c1'), contains('c2')));
        expect(lastQuery().containsKey('is_active'), isFalse);
      },
    );

    test(
      'Choirs I manage asks for those, even ones I am not a member of',
      () async {
        const mgr = ChoirRelations(
          memberOf: {'c1'},
          managed: {'c1', 'c7', 'c8'},
        );
        await service.search(filter: ChoirFilter.managed, relations: mgr);
        final id = lastQuery()['id']!;
        expect(id, startsWith('in.('));
        expect(id, allOf(contains('c1'), contains('c7'), contains('c8')));
        expect(lastQuery().containsKey('is_active'), isFalse);
      },
    );

    test('Available leaves out the choirs I manage', () async {
      const mgr = ChoirRelations(memberOf: {'c1'}, managed: {'c7'});
      await service.search(filter: ChoirFilter.available, relations: mgr);
      expect(lastQuery()['id'], allOf(startsWith('not.in.('), contains('c7')));
    });

    test('managing nothing does not ask the database', () async {
      final page = await service.search(filter: ChoirFilter.managed);
      expect(page.choirs, isEmpty);
      expect(asked, isEmpty);
    });

    test('Pending asks for the choirs with a waiting request', () async {
      await service.search(filter: ChoirFilter.pending, relations: relations);
      expect(lastQuery()['id'], allOf(startsWith('in.('), contains('c3')));
      expect(lastQuery()['id'], isNot(contains('c1')));
    });

    test('Available leaves out choirs they are in or have asked', () async {
      await service.search(filter: ChoirFilter.available, relations: relations);
      final id = lastQuery()['id']!;
      expect(id, startsWith('not.in.('));
      expect(id, allOf(contains('c1'), contains('c2'), contains('c3')));
    });

    test('a filter that can match nothing does not ask the database', () async {
      final mine = await service.search(filter: ChoirFilter.mine);
      final pending = await service.search(filter: ChoirFilter.pending);
      expect(mine.choirs, isEmpty);
      expect(pending.choirs, isEmpty);
      expect(asked, isEmpty);
    });
  });

  group('counts, places and relations', () {
    test('the total is the database count of active choirs', () async {
      expect(await service.totalActive(), 45);
      expect(asked.last.method, 'HEAD');
      expect(lastQuery()['is_active'], 'eq.true');
    });

    test('a failed count is null, not zero', () async {
      failing = true;
      expect(await service.totalActive(), isNull);
    });

    test('facets list each diocese with its parishes', () {
      final f = ChoirDirectoryService.facetsFromRows([
        {'diocese': 'Moshi', 'parish': 'A'},
        {'diocese': 'Moshi', 'parish': 'B'},
        {'diocese': 'Arusha', 'parish': ''},
        {'diocese': '', 'parish': 'Lost'},
      ]);
      expect(f.dioceses, ['Arusha', 'Moshi']);
      expect(f.parishes('Moshi'), ['A', 'B']);
      expect(f.parishes(null), ['A', 'B']);
      expect(f.parishes('Arusha'), isEmpty);
    });

    test('relations: only active memberships count, with their roles', () {
      final r = ChoirDirectoryService.relationsFromRows(
        [
          {
            'choir_id': 'a',
            'role': 'leader',
            'status': 'active',
            'metadata': {
              'extra_roles': ['committee'],
            },
          },
          {'choir_id': 'b', 'role': 'choir', 'status': 'inactive'},
          {'choir_id': 'c', 'role': 'choir', 'status': 'active'},
        ],
        [
          {'id': 'r1', 'choir_id': 'd'},
        ],
      );
      expect(r.memberOf, {'a', 'c'});
      expect(r.roles['a'], ['leader', 'committee']);
      expect(r.pending, {'d': 'r1'});
    });
  });
}
