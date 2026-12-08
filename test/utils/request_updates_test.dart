import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/request_updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

MemberRequestModel request(String id, {String? handledAt, String? status}) =>
    MemberRequestModel.fromJson({
      'id': id,
      'status': status ?? 'pending',
      'handled_at': handledAt,
      'created_at': '2026-11-01T00:00:00Z',
    });

void main() {
  group('RequestUpdates.unseen', () {
    test('an unanswered request has nothing new', () {
      expect(RequestUpdates.unseen([request('a')], {}), isEmpty);
    });

    test('an answer never opened is new', () {
      final r = request('a', handledAt: '2026-11-02T10:00:00Z');
      expect(RequestUpdates.unseen([r], {}), [r]);
    });

    test('an answer already read is not new', () {
      final r = request('a', handledAt: '2026-11-02T10:00:00Z');
      expect(
        RequestUpdates.unseen([r], {'a': DateTime.utc(2026, 11, 2, 10)}),
        isEmpty,
      );
    });

    test('a later answer after reading is new again', () {
      final r = request('a', handledAt: '2026-11-03T10:00:00Z');
      expect(RequestUpdates.unseen([r], {'a': DateTime.utc(2026, 11, 2, 10)}), [
        r,
      ]);
    });
  });

  group('RequestUpdates storage', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('remembers what was read', () async {
      final r = request('a', handledAt: '2026-11-02T10:00:00Z');
      await RequestUpdates.markSeen(r);
      final seen = await RequestUpdates.loadSeen();
      expect(seen['a'], DateTime.utc(2026, 11, 2, 10));
      expect(RequestUpdates.unseen([r], seen), isEmpty);
    });

    test('marking an unanswered request does nothing', () async {
      await RequestUpdates.markSeen(request('a'));
      expect(await RequestUpdates.loadSeen(), isEmpty);
    });
  });

  group('request status', () {
    test('responded is still open for the member but needs no officer', () {
      final r = request('a', status: 'responded');
      expect(r.status, MemberRequestStatus.responded);
      expect(r.isOpen, isTrue);
      expect(r.needsAction, isFalse);
    });

    test('pending and in review need an officer', () {
      expect(request('a').needsAction, isTrue);
      expect(request('a', status: 'in_review').needsAction, isTrue);
    });

    test('resolved and rejected are closed', () {
      expect(request('a', status: 'resolved').isOpen, isFalse);
      expect(request('a', status: 'rejected').isOpen, isFalse);
    });
  });
}
