import 'dart:convert';

import 'package:choir_management_system/controllers/attendance_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/services/attendance_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stands in for Supabase: at most 1,000 rows per request, and record ids
/// must be UUIDs.
class _Server {
  final records = <Map<String, dynamic>>[];
  final saved = <Map<String, dynamic>>[];
  bool down = false;

  static final _uuid = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

  Future<http.Response> handle(http.Request request) async {
    http.Response reply(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
    if (down) return reply({'message': 'unavailable'}, 500);

    if (request.method == 'GET') {
      if (!request.url.path.endsWith('/attendance_records')) return reply([]);
      final query = request.url.queryParameters;
      final session = query['session_id']?.replaceFirst('eq.', '');
      final matching = [
        for (final r in records)
          if (session == null || r['session_id'] == session) r,
      ];
      final offset = int.parse(query['offset'] ?? '0');
      final limit = int.parse(query['limit'] ?? '1000');
      return reply(
        matching.skip(offset).take(limit < 1000 ? limit : 1000).toList(),
      );
    }

    final body = jsonDecode(request.body);
    final rows = (body is List ? body : [body]).cast<Map<String, dynamic>>();
    if (request.url.path.endsWith('/attendance_records') &&
        rows.any((r) => !_uuid.hasMatch('${r['id']}'))) {
      return reply({'message': 'invalid input syntax for type uuid'}, 400);
    }
    saved.addAll(rows);
    return reply([], 201);
  }
}

void main() {
  const choir = '00000000-0000-4000-8000-0000000000c1';
  const member = '00000000-0000-4000-8000-0000000000a1';
  const noLogin = '00000000-0000-4000-8000-0000000000a2';
  const user = '00000000-0000-4000-8000-0000000000b1';
  const leader = '00000000-0000-4000-8000-0000000000b2';
  final server = _Server();

  Map<String, dynamic> row(int i, String session) => {
    'id': '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
    'session_id': session,
    'member_id': member,
    'status': 'present',
    'recorded_at': '2026-01-01T10:00:00Z',
    'attendance_sessions': {'choir_id': choir, 'date': '2026-01-01'},
  };

  AttendanceSessionModel session(String id) => AttendanceSessionModel(
    id: id,
    choirId: choir,
    leaderId: leader,
    date: DateTime(2026),
    startTime: DateTime(2026),
    eventType: EventType.service,
    title: 'Mass',
    createdAt: DateTime(2026),
  );

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server.handle),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
      ),
      debug: false,
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server.records.clear();
    server.saved.clear();
    server.down = false;
  });

  test('reads every record, not only the first 1,000', () async {
    server.records.addAll([for (var i = 0; i < 2500; i++) row(i, 's1')]);
    final all = await AttendanceService().getChoirAttendance(choir);
    expect(all, hasLength(2500));
  });

  test('an old session keeps its marks however many came after', () async {
    server.records.addAll([for (var i = 0; i < 1200; i++) row(i, 'new')]);
    server.records.add(row(5000, 'old'));
    final controller = AttendanceController();
    expect(await controller.selectSession(session('old')), isTrue);
    expect(controller.currentSessionRecords, hasLength(1));
  });

  test('unreadable marks are an error, not an empty session', () async {
    server.records.add(row(1, 's1'));
    final controller = AttendanceController();
    await controller.selectSession(session('s1'));

    server.down = true;
    expect(await controller.selectSession(session('s2')), isFalse);
    expect(controller.currentSessionRecords, isEmpty);
  });

  test('marking all saves UUID ids and the right user ids', () async {
    final controller = AttendanceController();
    await controller.selectSession(session('s1'));
    final ok = await controller.bulkRecordAttendance(
      sessionId: 's1',
      status: AttendanceStatus.present,
      members: {member: user, noLogin: ''},
      recordedBy: leader,
    );
    expect(ok, isTrue);
    expect(
      {for (final r in server.saved) r['member_id']: r['user_id']},
      {member: user, noLogin: null},
    );
  });

  test('one new mark is saved', () async {
    final controller = AttendanceController();
    await controller.selectSession(session('s1'));
    final ok = await controller.recordAttendance(
      sessionId: 's1',
      memberId: member,
      userId: user,
      status: AttendanceStatus.late,
      recordedBy: leader,
    );
    expect(ok, isTrue);
    expect(server.saved.single['status'], 'late');
  });

  test('a failed save is reported and undone on screen', () async {
    server.records.add(row(1, 's1'));
    final controller = AttendanceController();
    await controller.selectSession(session('s1'));
    server.down = true;

    final edited = await controller.updateAttendanceRecord(
      recordId: controller.currentSessionRecords.single.id,
      status: AttendanceStatus.absent,
    );
    final added = await controller.recordAttendance(
      sessionId: 's1',
      memberId: noLogin,
      userId: '',
      status: AttendanceStatus.present,
      recordedBy: leader,
    );
    expect([edited, added], [false, false]);
    expect(
      controller.currentSessionRecords.single.status,
      AttendanceStatus.present,
    );
  });

  test('a session the server refused is not reported as created', () async {
    server.down = true;
    final ok = await AttendanceController().createAttendanceSession(
      choirId: choir,
      title: 'Mass',
      eventType: EventType.service,
      leaderId: leader,
    );
    expect(ok, isFalse);
  });

  test('an excuse is saved with its reason, and cleared on arrival', () async {
    final controller = AttendanceController();
    await controller.selectSession(session('s1'));
    await controller.recordAttendance(
      sessionId: 's1',
      memberId: member,
      userId: user,
      status: AttendanceStatus.excused,
      absenceReason: 'sick',
      recordedBy: leader,
    );
    expect(server.saved.last['status'], 'excused');
    expect(server.saved.last['absence_reason'], 'sick');

    await controller.updateAttendanceRecord(
      recordId: controller.currentSessionRecords.single.id,
      status: AttendanceStatus.present,
    );
    expect(server.saved.last['status'], 'present');
    expect(server.saved.last['absence_reason'], isNull);
  });

  test('marking all absent keeps excuses', () async {
    server.records.add({
      ...row(1, 's1'),
      'status': 'excused',
      'absence_reason': 'travel',
    });
    final controller = AttendanceController();
    await controller.selectSession(session('s1'));
    await controller.bulkRecordAttendance(
      sessionId: 's1',
      status: AttendanceStatus.absent,
      members: {member: user, noLogin: ''},
      recordedBy: leader,
    );
    expect(
      {
        for (final r in server.saved)
          r['member_id']: '${r['status']} ${r['absence_reason']}',
      },
      {member: 'excused travel', noLogin: 'absent null'},
    );
  });
}
