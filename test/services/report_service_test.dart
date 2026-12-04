import 'dart:convert';

import 'package:choir_management_system/services/report_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const sessionCount = 250;
  final requests = <Uri>[];

  String uuid(int i) =>
      '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}';

  // Every session has three records: present, late and absent.
  final sessions = [
    for (var i = 0; i < sessionCount; i++)
      {
        'id': uuid(i),
        'choir_id': 'c1',
        'date': '2026-01-01',
        'event_type': i.isEven ? 'rehearsal' : 'service',
        'title': 'S$i',
      },
  ];
  final records = [
    for (var i = 0; i < sessionCount; i++)
      for (final (j, status) in ['present', 'late', 'absent'].indexed)
        {
          'id': uuid(100000 + i * 3 + j),
          'session_id': uuid(i),
          'member_id': 'm$j',
          'status': status,
          'choir_members': {'registration_number': 'R$j', 'users': {}},
        },
  ];

  Future<http.Response> server(http.Request request) async {
    requests.add(request.url);
    http.Response reply(Object body) => http.Response(
      jsonEncode(body),
      200,
      request: request,
      headers: {'content-type': 'application/json'},
    );
    final path = request.url.path;
    final query = request.url.queryParameters;
    final offset = int.parse(query['offset'] ?? '0');
    final limit = int.parse(query['limit'] ?? '1000');
    List page(List rows) => rows.skip(offset).take(limit).toList();

    if (path.endsWith('/attendance_sessions')) return reply(page(sessions));
    if (path.endsWith('/attendance_records')) {
      final wanted = RegExp(
        r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}',
      ).allMatches(query['session_id'] ?? '').map((m) => m.group(0)).toSet();
      return reply(
        page([
          for (final r in records)
            if (wanted.contains(r['session_id'])) r,
        ]),
      );
    }
    if (path.endsWith('/choirs')) {
      return reply([
        {'id': 'c1', 'name': 'Choir'},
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

  setUp(requests.clear);

  test('the attendance report reads many sessions in a few requests', () async {
    final report = await ReportService().generateAttendanceReport(
      choirId: 'c1',
    );

    final recordRequests = requests
        .where((u) => u.path.endsWith('/attendance_records'))
        .length;
    // 250 sessions, 100 to a request. It used to be one request each.
    expect(recordRequests, lessThanOrEqualTo(3));

    final bySession = report['records_by_session'] as Map;
    expect(bySession, hasLength(sessionCount));
    expect(
      bySession.values.every((rows) => (rows as List).length == 3),
      isTrue,
    );
    // Two of three were there at every session.
    expect(
      (report['summary'] as Map)['avg_attendance_rate'],
      closeTo(200 / 3, 0.001),
    );
    final members = report['member_attendance'] as Map;
    expect(members['m0']['present'], sessionCount);
    expect(members['m1']['late'], sessionCount);
    expect(members['m2']['absent'], sessionCount);
  });

  test(
    'a session with nothing recorded does not pull the average down',
    () async {
      final extra = {
        'id': uuid(9999),
        'choir_id': 'c1',
        'date': '2026-01-02',
        'event_type': 'rehearsal',
        'title': 'Nobody marked',
      };
      sessions.add(extra);
      addTearDown(() => sessions.remove(extra));
      final report = await ReportService().generateAttendanceReport(
        choirId: 'c1',
      );
      expect((report['summary'] as Map)['total_sessions'], sessionCount + 1);
      // Still two in three: the empty session has no marks to count.
      expect(
        (report['summary'] as Map)['avg_attendance_rate'],
        closeTo(200 / 3, 0.001),
      );
    },
  );

  test(
    'the average is over all marks together, excused counted as not attending',
    () async {
      final extraRecords = [
        for (var j = 0; j < 3; j++)
          {
            'id': uuid(300000 + j),
            'session_id': uuid(0),
            'member_id': 'x$j',
            'status': 'excused',
            'choir_members': {'registration_number': 'X$j', 'users': {}},
          },
      ];
      records.addAll(extraRecords);
      addTearDown(() => records.removeWhere(extraRecords.contains));
      final report = await ReportService().generateAttendanceReport(
        choirId: 'c1',
      );
      // 250 x (present, late, absent) + 3 excused: 500 attended of 753 marks.
      expect(
        (report['summary'] as Map)['avg_attendance_rate'],
        closeTo(500 / 753 * 100, 0.001),
      );
    },
  );

  test(
    'the financial report reaches the end of the last day and starts at the right instant',
    () async {
      await ReportService().generateFinancialReport(
        choirId: 'c1',
        fromDate: DateTime(2026, 12, 1),
        toDate: DateTime(2026, 12, 31),
      );
      final request = requests.lastWhere((u) => u.path.endsWith('/payments'));
      final limits = request.queryParametersAll['payment_date'] ?? const [];
      final from = DateTime.parse(
        limits.firstWhere((v) => v.startsWith('gte.')).substring(4),
      );
      final to = DateTime.parse(
        limits.firstWhere((v) => v.startsWith('lt.')).substring(3),
      );
      // Real instants, not clock times without a zone.
      expect(limits.every((v) => v.endsWith('Z')), isTrue);
      expect(from, DateTime(2026, 12, 1).toUtc());
      // "Up to the 31st" means before the start of 1 January: the whole of the
      // 31st is inside the period.
      expect(to, DateTime(2027, 1, 1).toUtc());
      expect(limits.any((v) => v.startsWith('lte.')), isFalse);
    },
  );

  test('a choir with no sessions makes no record requests', () async {
    final none = sessions.toList();
    sessions.clear();
    addTearDown(() => sessions.addAll(none));
    final report = await ReportService().generateAttendanceReport(
      choirId: 'c1',
    );
    expect(
      requests.where((u) => u.path.endsWith('/attendance_records')),
      isEmpty,
    );
    expect((report['summary'] as Map)['total_sessions'], 0);
  });

  test('the overview puts the three reports and the choir together', () async {
    final report = await ReportService().generateChoirOverviewReport(
      choirId: 'c1',
    );
    expect(report['report_type'], 'choir_overview');
    expect((report['choir_info'] as Map)['name'], 'Choir');
    expect((report['attendance'] as Map)['total_sessions'], sessionCount);
    expect(
      ((report['detailed_data'] as Map)['attendance'] as Map)['report_type'],
      'attendance',
    );
  });
}
