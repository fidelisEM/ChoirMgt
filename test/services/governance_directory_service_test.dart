import 'dart:convert';

import 'package:choir_management_system/services/governance_directory_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String, List<dynamic>>{};
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    final decoded = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body);
    calls.putIfAbsent('$fn:${r.method}', () => []).add(decoded);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (failWith != null)
      return reply({'message': failWith, 'code': '42501'}, 403);
    switch (fn) {
      case 'governance_appointments_page':
        final offset = (decoded as Map)['p_offset'] as int;
        final n = (450 - offset).clamp(0, 200);
        return reply({
          'total': 450,
          'manager': true,
          'rows': [
            for (var i = 0; i < n; i++)
              {
                'id': 'a${offset + i}',
                'body': 'board',
                'position_id': 'p',
                'position_name': 'Member',
                'member_id': 'm${offset + i}',
                'full_name': 'P${offset + i}',
                'appointed_on': '2026-01-01',
                'term_start': '2026-01-01',
                'status': 'active',
              },
          ],
        });
      case 'governance_overview':
        return reply({
          'board': 5,
          'office': 4,
          'committees': 3,
          'meetings': 2,
          'pending': 1,
          'active': 9,
          'expired': 1,
          'expiring': 2,
          'next_meetings': [],
          'recent_decisions': [],
          'recent_activity': [],
        });
      case 'complete_expired_governance_terms':
        return reply(3);
      case 'invite_governance_meeting':
        return reply(7);
      default:
        return reply([]);
    }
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

  final svc = GovernanceDirectoryService();

  test(
    'appointments are asked for by choir, body, scope, filters and page',
    () async {
      final page = await svc.appointments(
        'c1',
        body: 'committee',
        committeeId: 'cm1',
        scope: 'former',
        positionId: 'pos',
        memberId: 'mem',
        from: DateTime(2024, 1, 5),
        to: DateTime(2025, 12, 31),
        query: ' chair ',
        limit: 20,
        offset: 40,
      );
      final p = calls['governance_appointments_page:POST']!.single as Map;
      expect(p['p_choir'], 'c1');
      expect(p['p_body'], 'committee');
      expect(p['p_committee'], 'cm1');
      expect(p['p_scope'], 'former');
      expect(p['p_position'], 'pos');
      expect(p['p_member'], 'mem');
      expect(p['p_from'], '2024-01-05');
      expect(p['p_to'], '2025-12-31');
      expect(p['p_query'], 'chair');
      expect(p['p_offset'], 40);
      expect(page.total, 450);
      expect(page.manager, isTrue);
    },
  );

  test('a report reads every page', () async {
    final all = await svc.allAppointments('c1', body: 'board');
    expect(all, hasLength(450));
    expect(all.map((a) => a.id).toSet(), hasLength(450));
  });

  test('a refusal is thrown, not shown as an empty board', () async {
    failWith = 'Not allowed to see this choir\'s governance';
    expect(() => svc.appointments('c1'), throwsA(anything));
  });

  test(
    'a new appointment sends the member and seat, nothing about the person',
    () async {
      final err = await svc.addAppointment(
        choirId: 'c1',
        body: 'board',
        positionId: 'pos',
        memberId: 'mem',
        appointedOn: DateTime(2026, 12, 1),
        termStart: DateTime(2026, 12, 1),
        termEnd: DateTime(2029, 11, 30),
        type: 'election',
        reference: ' EL-1 ',
        createdBy: 'me',
      );
      expect(err, isNull);
      final row = calls['governance_appointments:POST']!.single as Map;
      expect(row['member_id'], 'mem');
      expect(row['term_end'], '2029-11-30');
      expect(row['reference'], 'EL-1');
      expect(row.keys, isNot(contains('full_name')));
      expect(row.keys, isNot(contains('phone')));
    },
  );

  test('the database\'s reason comes back when it refuses', () async {
    failWith = 'All 1 seat(s) of this position are filled';
    final err = await svc.addAppointment(
      choirId: 'c1',
      body: 'board',
      positionId: 'pos',
      memberId: 'mem',
      appointedOn: DateTime(2026),
      termStart: DateTime(2026),
      createdBy: 'me',
    );
    expect(err, contains('seat(s)'));
  });

  test(
    'ending goes through the function, with status and reason; nothing is deleted',
    () async {
      expect(
        await svc.endAppointment('a1', 'removed', reason: 'Misconduct'),
        isNull,
      );
      final p = calls['end_governance_appointment:POST']!.single as Map;
      expect(p['p_status'], 'removed');
      expect(p['p_reason'], 'Misconduct');
      expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
    },
  );

  test('closing expired terms reports how many', () async {
    final r = await svc.completeExpired('c1');
    expect(r.count, 3);
    expect(r.error, isNull);
  });

  test(
    'the overview reads the database; unreadable is null, not zero',
    () async {
      final o = await svc.overview('c1');
      expect(o!.board, 5);
      expect(o.expired, 1);
      failWith = 'down';
      expect(await svc.overview('c1'), isNull);
    },
  );

  test('inviting returns how many were invited', () async {
    expect((await svc.invite('m1')).count, 7);
  });

  test(
    'attendance is saved with the status; a reason only when excused',
    () async {
      await svc.setMark('m1', 'mem', 'excused', reason: 'Sick', by: 'me');
      await svc.setMark('m1', 'mem2', 'present', reason: 'ignored', by: 'me');
      final sent = calls['governance_meeting_attendance:POST']!;
      expect((sent[0] as Map)['reason'], 'Sick');
      expect((sent[1] as Map)['reason'], isNull);
    },
  );

  test('documents are archived, never deleted', () async {
    await svc.archiveDocument('d1');
    expect(calls['governance_documents:PATCH'], hasLength(1));
    expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
  });
}
