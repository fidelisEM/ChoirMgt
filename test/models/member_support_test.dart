import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/screens/member/member_requests_screen.dart';
import 'package:flutter_test/flutter_test.dart';

MemberRequestModel request({
  String id = 'r',
  String type = 'welfare',
  String status = 'pending',
  String priority = 'normal',
  String created = '2026-11-10T10:00:00Z',
  bool anonymous = false,
  String? assignedTo,
  String? subtype,
}) => MemberRequestModel.fromJson({
  'id': id,
  'type': type,
  'status': status,
  'priority': priority,
  'created_at': created,
  'is_anonymous': anonymous,
  'assigned_to': assignedTo,
  'subtype': subtype,
});

void main() {
  test('reads the case fields', () {
    final r = request(
      priority: 'urgent',
      anonymous: true,
      assignedTo: 'officer',
      subtype: 'sickness',
    );
    expect(r.urgent, isTrue);
    expect(r.anonymous, isTrue);
    expect(r.assignedTo, 'officer');
    expect(r.subtype, 'sickness');
  });

  test('every private kind of request offers choices', () {
    for (final type in [
      MemberRequestType.prayer,
      MemberRequestType.welfare,
      MemberRequestType.feedback,
    ]) {
      expect(requestSubtypes[type], isNotEmpty, reason: type.name);
    }
  });

  group('sortForLeaders', () {
    test('urgent first, then unanswered, then newest', () {
      final sorted = sortForLeaders([
        request(id: 'old', created: '2026-11-01T00:00:00Z'),
        request(
          id: 'answered',
          status: 'responded',
          created: '2026-11-20T00:00:00Z',
        ),
        request(id: 'new', created: '2026-11-15T00:00:00Z'),
        request(
          id: 'urgent',
          priority: 'urgent',
          created: '2026-11-02T00:00:00Z',
        ),
      ]);
      expect(sorted.map((r) => r.id), ['urgent', 'new', 'old', 'answered']);
    });
  });

  group('matchesRequestFilter', () {
    test('filters by kind, urgency and who took the case', () {
      final prayer = request(type: 'prayer');
      final urgent = request(priority: 'urgent');
      final mine = request(assignedTo: 'me');
      final payment = request(type: 'payment_correction');

      expect(matchesRequestFilter(prayer, RequestFilter.prayer, 'me'), isTrue);
      expect(
        matchesRequestFilter(prayer, RequestFilter.welfare, 'me'),
        isFalse,
      );
      expect(matchesRequestFilter(urgent, RequestFilter.urgent, 'me'), isTrue);
      expect(matchesRequestFilter(mine, RequestFilter.mine, 'me'), isTrue);
      expect(matchesRequestFilter(mine, RequestFilter.mine, 'other'), isFalse);
      expect(
        matchesRequestFilter(payment, RequestFilter.corrections, 'me'),
        isTrue,
      );
      expect(matchesRequestFilter(payment, RequestFilter.all, 'me'), isTrue);
    });
  });
}
