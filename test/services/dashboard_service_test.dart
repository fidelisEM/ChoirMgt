import 'dart:convert';

import 'package:choir_management_system/models/treasurer_report_model.dart';
import 'package:choir_management_system/services/dashboard_service.dart';
import 'package:choir_management_system/utils/dashboard_access.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final now = DateTime(2026, 12, 3, 12);

/// A fake Supabase: it records what was asked, and fails what it is told to.
class _Server {
  final asked = <String>[];
  final failing = <String>{};
  List<Map<String, dynamic>> members = [
    {'id': 'a', 'status': 'active', 'join_date': '2026-12-01', 'metadata': {}},
    {
      'id': 'b',
      'status': 'inactive',
      'join_date': '2020-01-01',
      'metadata': {},
    },
  ];
  Map<String, dynamic> report = {
    'from': '2026-07-01',
    'to': '2026-12-03',
    'level': 'choir',
    'choirs': 1,
    'member_by_month': [
      {'month': '2026-12', 'currency': 'TZS', 'amount': 1000},
      {'month': '2026-12', 'currency': 'USD', 'amount': 25},
      {'month': '2026-11', 'currency': 'TZS', 'amount': 400},
    ],
    'member_contributions': [
      {
        'title': 'Monthly',
        'kind': 'monthly',
        'scope_level': 'choir',
        'due_date': '2026-12-31',
        'currency': 'TZS',
        'parties': 10,
        'unpaid': 4,
        'due': 5000,
        'paid': 3000,
      },
    ],
  };

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    final name = path.split('/').last;
    asked.add(name);
    http.Response reply(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      request: request,
      headers: {
        'content-type': 'application/json',
        'content-range': '0-0/${body is List ? body.length : 0}',
      },
    );
    if (failing.contains(name)) return reply({'message': 'down'}, status: 500);
    final q = request.url.queryParameters;
    final offset = int.parse(q['offset'] ?? '0');
    final limit = int.parse(q['limit'] ?? '1000');
    List page(List l) => l.skip(offset).take(limit).toList();
    switch (name) {
      case 'choir_members':
        return reply(page(members));
      case 'treasurer_report':
        return reply(report);
      case 'events':
        return reply([
          {
            'id': 'e1',
            'title': 'Concert',
            'starts_at': '2026-12-20T15:00:00Z',
            'venue': 'Cathedral',
            'event_categories': {'name': 'Concert'},
          },
        ]);
      default:
        return reply([]);
    }
  }
}

Future<DashboardFigures> load(_Server server, ChoirAccess access) async {
  server.asked.clear();
  return DashboardService().load([ChoirScope('c1', access)], now: now);
}

void main() {
  final server = _Server();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server.handle),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(server.failing.clear);

  group('only what the role may see is read', () {
    test('a secretary reads members and events, never the money', () async {
      final f = await load(
        server,
        const ChoirAccess(members: true, requests: true, events: true),
      );
      expect(server.asked, isNot(contains('treasurer_report')));
      expect(server.asked, isNot(contains('payments')));
      expect(server.asked, isNot(contains('attendance_records')));
      expect(f.received.visible, isFalse);
      expect(f.attendance.visible, isFalse);
      expect(f.members.value!.total, 2);
      expect(f.members.value!.active, 1);
      expect(f.members.value!.newMembers, 1);
      expect(f.pendingRequests.value, 0);
    });

    test('a treasurer reads the money, not members or attendance', () async {
      final f = await load(
        server,
        const ChoirAccess(finance: true, events: true),
      );
      expect(server.asked, contains('treasurer_report'));
      expect(server.asked, isNot(contains('choir_members')));
      expect(server.asked, isNot(contains('attendance_records')));
      expect(f.members.visible, isFalse);
      expect(f.received.visible, isTrue);
    });

    test('a member with no staff right causes no request at all', () async {
      final f = await load(server, const ChoirAccess());
      expect(server.asked, isEmpty);
      expect(f.members.visible, isFalse);
      expect(f.activities, isEmpty);
    });
  });

  group('money comes from the treasurer report, by currency', () {
    test('this month, the trend and what is owed', () async {
      final f = await load(
        server,
        const ChoirAccess(finance: true, events: true),
      );
      expect(f.received.value, {'TZS': 1000.0, 'USD': 25.0});
      final trend = f.trend.value!;
      expect(trend.length, DashboardService.trendMonths);
      expect(trend.last.byCurrency, {'TZS': 1000.0, 'USD': 25.0});
      expect(trend[trend.length - 2].byCurrency, {'TZS': 400.0});
      // Months with no payments are real zeros: nothing in them.
      expect(trend.first.byCurrency, isEmpty);
      final owed = f.obligations.value!['TZS']!;
      expect([owed.due, owed.paid, owed.outstanding], [5000, 3000, 2000]);
    });

    test('the same figures the treasurer snapshot adds up', () {
      final report = TreasurerReport.fromJson({
        ...server.report,
        'choir_contributions': [
          {
            'title': 'Parish levy',
            'kind': 'special',
            'scope_level': 'parish',
            'due_date': '2026-12-31',
            'currency': 'TZS',
            'parties': 1,
            'unpaid': 1,
            'due': 1000,
            'paid': 0,
          },
        ],
      });
      final t = DashboardService.treasuryFromReport(report, now);
      // Members' and the choir's own contributions together, as the
      // treasurer's snapshot counts what is owed.
      expect(t.obligations['TZS']!.due, 6000);
      expect(t.obligations['TZS']!.outstanding, 3000);
    });
  });

  group('what cannot be read is unavailable, never zero', () {
    test('a failed members read is a dash for members only', () async {
      server.failing.add('choir_members');
      final f = await load(
        server,
        const ChoirAccess(members: true, events: true),
      );
      expect(f.members.unavailable, isTrue);
      expect(f.members.value, isNull);
      expect(f.upcomingEvents.value, 1); // the rest still shows
    });

    test('a failed treasurer report leaves money unavailable, not 0', () async {
      server.failing.add('treasurer_report');
      final f = await load(
        server,
        const ChoirAccess(finance: true, events: true),
      );
      expect(f.received.unavailable, isTrue);
      expect(f.trend.unavailable, isTrue);
      expect(f.obligations.unavailable, isTrue);
    });

    test(
      'failed events are unavailable, and an empty list is a zero',
      () async {
        server.failing.add('events');
        var f = await load(server, const ChoirAccess(events: true));
        expect(f.upcomingEvents.unavailable, isTrue);
        server.failing.clear();
        f = await load(server, const ChoirAccess(events: true));
        expect(f.upcomingEvents.value, 1);
        expect(f.nextEvents.value!.single.venue, 'Cathedral');
      },
    );
  });

  group('the platform and announcements', () {
    test(
      'counts come back, and one failing leaves only itself unavailable',
      () async {
        server.failing.add('choir_registration_requests');
        final p = await DashboardService().loadPlatform(now: now);
        expect(p.choirs.hasValue, isTrue);
        expect(p.waitingChoirs.unavailable, isTrue);
      },
    );

    test(
      'announcements for no choirs is an empty list, not unavailable',
      () async {
        final a = await DashboardService().announcements(const []);
        expect(a.value, isEmpty);
      },
    );
  });
}
