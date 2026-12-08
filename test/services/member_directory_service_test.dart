import 'dart:convert';

import 'package:choir_management_system/services/member_directory_service.dart';
import 'package:choir_management_system/utils/member_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String, List<Map<String, dynamic>>>{};
  var total = 45;
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    final body = r.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(r.body) as Map<String, dynamic>;
    calls.putIfAbsent(fn, () => []).add(body);
    if (failWith != null) {
      return http.Response(
        jsonEncode({'message': failWith, 'code': '42501'}),
        403,
        request: r,
        headers: {'content-type': 'application/json'},
      );
    }
    Object out = [];
    if (fn == 'members_page') {
      final offset = body['p_offset'] as int;
      final limit = body['p_limit'] as int;
      final n = (total - offset).clamp(0, limit);
      out = {
        'total': total,
        'contact': true,
        'rows': [
          for (var i = 0; i < n; i++)
            {
              'id': 'm${offset + i}',
              'member_id': 'KTB${offset + i}',
              'status': 'active',
              'role': 'choir',
              'metadata': {},
              'full_name': 'Member ${offset + i}',
            },
        ],
      };
    } else if (fn == 'members_summary') {
      out = {
        'total': 45,
        'active': 40,
        'inactive': 3,
        'suspended': 2,
        'new': 4,
        'pending': 1,
      };
    } else if (fn.startsWith('set_members')) {
      out = (body['p_members'] as List).length;
    }
    return http.Response(
      jsonEncode(out),
      200,
      request: r,
      headers: {'content-type': 'application/json'},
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
    calls.clear();
    total = 45;
    failWith = null;
  });

  final dir = MemberDirectoryService();

  test('search, filters, sort and the page go to the database', () async {
    final page = await dir.page(
      'c1',
      MemberQuery(
        text: ' ann ',
        status: 'active',
        voice: 'alto',
        role: 'leader',
        joinedFrom: DateTime(2026, 1, 5),
        sort: MemberSort.joined,
        descending: true,
        page: 2,
        pageSize: 20,
      ),
    );
    final p = calls['members_page']!.single;
    expect(p['p_choir'], 'c1');
    expect(p['p_query'], 'ann');
    expect(p['p_status'], 'active');
    expect(p['p_voice'], 'alto');
    expect(p['p_role'], 'leader');
    expect(p['p_from'], '2026-01-05');
    expect(p['p_sort'], 'joined');
    expect(p['p_desc'], true);
    expect(p['p_limit'], 20);
    expect(p['p_offset'], 40);
    expect(page.total, 45);
    expect(page.rows, hasLength(5));
    expect(page.canSeeContact, isTrue);
  });

  test('an empty search sends no search at all', () async {
    await dir.page('c1', const MemberQuery(text: '  '));
    expect(calls['members_page']!.single['p_query'], isNull);
  });

  test('an export reads every page, not just the first', () async {
    total = 450;
    final all = await dir.all('c1', const MemberQuery());
    expect(all, hasLength(450));
    expect(all.map((m) => m.id).toSet(), hasLength(450));
    expect(calls['members_page'], hasLength(3));
  });

  test('a refusal is thrown, not shown as an empty list', () async {
    failWith = 'Not allowed to see this choir\'s members';
    expect(() => dir.page('c1', const MemberQuery()), throwsA(anything));
  });

  test('the counts come from the database; failure gives null', () async {
    final s = await dir.summary('c1');
    expect(s!.total, 45);
    expect(s.pending, 1);
    failWith = 'down';
    expect(await dir.summary('c1'), isNull);
  });

  test('status changes go in one call with the reason', () async {
    final r = await dir.setStatus(['a', 'b', 'c'], 'inactive', reason: 'moved');
    expect(r.error, isNull);
    expect(r.changed, 3);
    final p = calls['set_members_status']!.single;
    expect(p['p_members'], ['a', 'b', 'c']);
    expect(p['p_status'], 'inactive');
    expect(p['p_reason'], 'moved');
  });

  test('a refused change returns the reason and changes nothing', () async {
    failWith = 'You cannot change your own status';
    final r = await dir.setStatus(['me'], 'inactive', reason: 'x');
    expect(r.changed, 0);
    expect(r.error, contains('own status'));
  });

  test('voice part can be set and cleared', () async {
    await dir.setVoicePart(['a'], 'tenor');
    await dir.setVoicePart(['a'], null);
    final sent = calls['set_members_voice_part']!;
    expect(sent[0]['p_voice'], 'tenor');
    expect(sent[1]['p_voice'], isNull);
  });
}
