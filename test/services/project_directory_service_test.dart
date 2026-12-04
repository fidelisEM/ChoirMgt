import 'dart:convert';

import 'package:choir_management_system/services/project_service.dart';
import 'package:choir_management_system/utils/project_directory.dart';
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
    if (failWith != null) {
      return reply({'message': failWith, 'code': '42501'}, 403);
    }
    final body = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};
    if (fn == 'projects_summary') {
      return reply({
        'total': 5,
        'proposed': 1,
        'approved': 1,
        'active': 2,
        'on_hold': 0,
        'completed': 1,
        'cancelled': 0,
        'rejected': 0,
        'attention': 1,
        'money': [
          {'currency': 'TZS', 'budget': 1000, 'received': 500, 'spent': 100},
          {'currency': 'USD', 'budget': 10, 'received': 5, 'spent': 1},
        ],
      });
    }
    if (fn == 'projects_page') {
      final offset = body['p_offset'] as int;
      final limit = body['p_limit'] as int;
      final n = (300 - offset).clamp(0, limit);
      return reply({
        'total': 300,
        'rows': [
          for (var i = 0; i < n; i++)
            {
              'id': 'p${offset + i}',
              'choir_id': 'c1',
              'code': 'PRJ-${offset + i}',
              'title': 'Project ${offset + i}',
              'status': 'active',
              'area': 'musical',
              'currency': 'TZS',
              'progress': 40,
              'coordinator': 'Ann',
              'tasks_total': 4,
              'tasks_done': 2,
              'overdue_tasks': 1,
              'attention': true,
              'received': 100,
              'spent': 20,
              'budget': 500,
            },
        ],
      });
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
    calls.clear();
    failWith = null;
  });

  final svc = ProjectService();

  test('counts and money by currency come from the database', () async {
    final s = await svc.summary('c1');
    expect(s!.total, 5);
    expect(s.attention, 1);
    expect(s.money!.map((m) => m.currency), ['TZS', 'USD']);
    expect(s.money![1].remaining, 4);
  });

  test('unreadable counts are null, never zero', () async {
    failWith = 'down';
    expect(await svc.summary('c1'), isNull);
  });

  test('every filter, the sort and the page go to the database', () async {
    final page = await svc.page(
      'c1',
      ProjectQuery(
        status: 'proposed',
        area: 'musical',
        coordinatorId: 'u1',
        currency: 'USD',
        from: DateTime(2026, 1, 2),
        to: DateTime(2026, 12, 31),
        text: ' drum ',
        attention: true,
        sort: ProjectSort.progress,
        descending: false,
        page: 3,
        pageSize: 10,
      ),
    );
    final p = calls['projects_page:POST']!.single as Map;
    expect(p['p_status'], 'proposed');
    expect(p['p_area'], 'musical');
    expect(p['p_coordinator'], 'u1');
    expect(p['p_currency'], 'USD');
    expect(p['p_from'], '2026-01-02');
    expect(p['p_to'], '2026-12-31');
    expect(p['p_query'], 'drum');
    expect(p['p_attention'], true);
    expect(p['p_sort'], 'progress');
    expect(p['p_desc'], false);
    expect(p['p_limit'], 10);
    expect(p['p_offset'], 30);
    expect(page.total, 300);
    expect(page.rows.first.coordinator, 'Ann');
    expect(page.rows.first.progress, 40);
    expect(page.rows.first.overdueTasks, 1);
    expect(page.rows.first.attention, isTrue);
  });

  test('an export reads every page', () async {
    final all = await svc.all('c1', const ProjectQuery());
    expect(all, hasLength(300));
    expect(all.map((p) => p.id).toSet(), hasLength(300));
  });

  test('a refusal is thrown, not an empty list', () async {
    failWith = 'Not allowed to see this choir\'s projects';
    expect(() => svc.page('c1', const ProjectQuery()), throwsA(anything));
  });

  test(
    'workflow steps call the database and return its reason on refusal',
    () async {
      expect(await svc.submit('p1'), isNull);
      expect(await svc.review('p1'), isNull);
      expect(await svc.decide('p1', false, note: 'No budget'), isNull);
      final d = calls['decide_project:POST']!.single as Map;
      expect(d['p_approve'], false);
      expect(d['p_note'], 'No budget');
      expect(await svc.start('p1'), isNull);
      expect(await svc.hold('p1', true), isNull);
      expect(await svc.cancel('p1', 'Funds gone'), isNull);
      expect(await svc.close('p1', 'All done'), isNull);
      expect(
        (calls['close_project:POST']!.single as Map)['p_report'],
        'All done',
      );

      failWith = 'You cannot decide on your own proposal';
      expect(await svc.decide('p1', true), contains('own proposal'));
    },
  );

  test(
    'funding goes in without a client-chosen currency; the database sets it',
    () async {
      final err = await svc.addFunding(
        projectId: 'p1',
        amount: 5000,
        recordedBy: 'u',
        source: 'Parish',
        reference: ' R-1 ',
      );
      expect(err, isNull);
      final row = calls['project_funding:POST']!.single as Map;
      expect(row['amount'], 5000);
      expect(row['reference'], 'R-1');
    },
  );

  test('a repeated reference is reported', () async {
    failWith = 'duplicate key value violates unique constraint';
    expect(
      await svc.addFunding(
        projectId: 'p1',
        amount: 1,
        recordedBy: 'u',
        reference: 'R-1',
      ),
      contains('duplicate'),
    );
  });

  test('a mistake is voided with a reason, never deleted', () async {
    expect(await svc.voidFunding('f1', 'Wrong amount'), isNull);
    expect(await svc.voidExpense('e1', 'Wrong project'), isNull);
    final f = calls['project_funding:PATCH']!.single as Map;
    expect(f['void_reason'], 'Wrong amount');
    expect(f['voided_at'], isNotNull);
    expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
  });
}
