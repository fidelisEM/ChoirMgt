import 'dart:convert';

import 'package:choir_management_system/services/attendance_summary_service.dart';
import 'package:choir_management_system/utils/attendance_figures.dart';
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
    final Object out = switch (fn) {
      'attendance_period_summary' => {
        'members': 30,
        'sessions': 4,
        'present': 50,
        'late': 10,
        'absent': 5,
        'excused': 5,
      },
      'attendance_sessions_page' => {
        'total': 1,
        'rows': [
          {
            'id': 's1',
            'title': 'Rehearsal',
            'event_type': 'rehearsal',
            'date': '2026-12-01',
            'present': 8,
            'late': 1,
            'absent': 1,
            'excused': 0,
            'recorded_by': 'Secretary',
          },
        ],
      },
      _ => {
        'weekly': [
          {
            'week': '2026-11-30',
            'present': 8,
            'late': 1,
            'absent': 1,
            'excused': 0,
          },
        ],
        'by_type': [
          {
            'event_type': 'rehearsal',
            'sessions': 1,
            'present': 8,
            'late': 1,
            'absent': 1,
            'excused': 0,
          },
        ],
        'members': [
          {
            'id': 'm1',
            'name': 'Ann',
            'member_id': 'K1',
            'voice': 'alto',
            'present': 3,
            'late': 0,
            'absent': 0,
            'excused': 1,
          },
        ],
      },
    };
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
    failWith = null;
  });

  final svc = AttendanceSummaryService();
  final span = DateSpan(DateTime(2026, 12), DateTime(2026, 12, 31));

  test('totals come from the database for the period', () async {
    final s = await svc.summary('c1', span);
    final p = calls['attendance_period_summary']!.single;
    expect(p['p_choir'], 'c1');
    expect(p['p_from'], '2026-12-01');
    expect(p['p_to'], '2026-12-31');
    expect(s!.members, 30);
    expect(s.sessions, 4);
    expect(s.counts.excused, 5);
    expect(s.counts.rate, closeTo(85.7, 0.1));
  });

  test('an unreadable summary is null, not zero', () async {
    failWith = 'down';
    expect(await svc.summary('c1', span), isNull);
    expect(await svc.analytics('c1', span), isNull);
  });

  test('history asks for the page, search and type', () async {
    final page = await svc.sessions(
      'c1',
      span: span,
      query: ' mass ',
      type: 'service',
      page: 2,
      size: 10,
    );
    final p = calls['attendance_sessions_page']!.single;
    expect(p['p_query'], 'mass');
    expect(p['p_type'], 'service');
    expect(p['p_limit'], 10);
    expect(p['p_offset'], 20);
    expect(page.total, 1);
    expect(page.rows.single.recordedBy, 'Secretary');
    expect(page.rows.single.counts.total, 10);
  });

  test('a refusal is thrown, not shown as an empty history', () async {
    failWith = 'Not allowed to see this choir\'s attendance';
    expect(() => svc.sessions('c1'), throwsA(anything));
  });

  test('trends, types and members are read', () async {
    final a = await svc.analytics('c1', span);
    expect(a!.weeks.single.counts.present, 8);
    expect(a.types.single.type, 'rehearsal');
    expect(a.members.single.counts.excused, 1);
    expect(a.members.single.voice, 'alto');
  });
}
