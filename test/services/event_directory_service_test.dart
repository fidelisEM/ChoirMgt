import 'dart:convert';

import 'package:choir_management_system/services/event_service.dart';
import 'package:choir_management_system/utils/event_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String, List<Map<String, dynamic>>>{};
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    final body = r.body.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(r.body) is Map
              ? jsonDecode(r.body) as Map<String, dynamic>
              : <String, dynamic>{});
    calls.putIfAbsent(fn, () => []).add(body);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (failWith != null) {
      return reply({'message': failWith, 'code': '42501'}, 403);
    }
    if (fn == 'events_summary') {
      return reply({
        'total': 9,
        'upcoming': 4,
        'ongoing': 1,
        'completed': 3,
        'cancelled': 1,
        'draft': 0,
      });
    }
    if (fn == 'events_page') {
      final offset = body['p_offset'] as int;
      final limit = body['p_limit'] as int;
      final n = (300 - offset).clamp(0, limit);
      return reply({
        'total': 300,
        'rows': [
          for (var i = 0; i < n; i++)
            {
              'id': 'e${offset + i}',
              'choir_id': 'c1',
              'title': 'Event ${offset + i}',
              'starts_at': '2026-12-10T15:00:00Z',
              'status': 'published',
              'phase': 'upcoming',
              'going': 2,
              'creator_name': 'Ann',
              'event_categories': {
                'id': 'k',
                'key': 'rehearsal',
                'name': 'Rehearsal',
                'color': '#6366F1',
              },
            },
        ],
      });
    }
    if (fn == 'start_event_attendance') return reply('s1');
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
    calls.clear();
    failWith = null;
  });

  final svc = EventService();

  test('the counts come from the database', () async {
    final s = await svc.summary('c1');
    expect(s!.total, 9);
    expect(s.ongoing, 1);
    expect(s.draft, 0);
    expect(calls['events_summary']!.single['p_choir'], 'c1');
  });

  test('unreadable counts are null, never zero', () async {
    failWith = 'down';
    expect(await svc.summary('c1'), isNull);
  });

  test('every filter, the sort and the page go to the database', () async {
    final page = await svc.page(
      'c1',
      EventQuery(
        phase: 'upcoming',
        categoryId: 'k',
        from: DateTime.utc(2026, 12),
        to: DateTime.utc(2027, 1),
        text: ' mass ',
        venue: 'Hall',
        organizer: 'Ann',
        sort: EventSort.title,
        descending: true,
        page: 2,
        pageSize: 10,
      ),
    );
    final p = calls['events_page']!.single;
    expect(p['p_phase'], 'upcoming');
    expect(p['p_category'], 'k');
    expect(p['p_from'], '2026-12-01T00:00:00.000Z');
    expect(p['p_to'], '2027-01-01T00:00:00.000Z');
    expect(p['p_query'], 'mass');
    expect(p['p_venue'], 'Hall');
    expect(p['p_organizer'], 'Ann');
    expect(p['p_sort'], 'title');
    expect(p['p_desc'], true);
    expect(p['p_limit'], 10);
    expect(p['p_offset'], 20);
    expect(page.total, 300);
    expect(page.rows.first.phase, 'upcoming');
    expect(page.rows.first.creatorName, 'Ann');
    expect(page.rows.first.category!.name, 'Rehearsal');
  });

  test('an export reads every page', () async {
    final all = await svc.all('c1', const EventQuery());
    expect(all, hasLength(300));
    expect(all.map((e) => e.id).toSet(), hasLength(300));
    expect(calls['events_page'], hasLength(2));
  });

  test('a refusal is thrown, not an empty list', () async {
    failWith = 'Not allowed to see this choir\'s events';
    expect(() => svc.page('c1', const EventQuery()), throwsA(anything));
  });

  test(
    'starting attendance goes through the one locked database step',
    () async {
      final id = await svc.startAttendance('e1');
      expect(id, 's1');
      expect(calls['start_event_attendance']!.single['p_event'], 'e1');
    },
  );
}
