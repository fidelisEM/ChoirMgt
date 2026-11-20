import 'package:choir_management_system/models/inapp_notification.dart';
import 'package:choir_management_system/utils/notification_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'every kind the database writes has a heading key and a destination',
    () {
      for (final kind in notificationKinds) {
        expect(notificationTitleKey(kind), 'nt_$kind');
        expect(notificationTab(kind), isNotNull, reason: kind);
      }
    },
  );

  test('an unknown kind gets a plain heading and goes nowhere', () {
    expect(notificationTitleKey('something_new'), 'nt_generic');
    expect(notificationTab('something_new'), isNull);
  });

  test('events open Events, programmes open Music, requests the dashboard', () {
    expect(notificationTab('event'), 8);
    expect(notificationTab('event_cancelled'), 8);
    expect(notificationTab('programme'), 3);
    expect(notificationTab('member_request'), 0);
    expect(notificationTab('join_approved'), 1);
  });

  test('time shows the clock today and the date otherwise', () {
    final now = DateTime(2026, 11, 20, 15, 30);
    expect(notificationTime(DateTime(2026, 11, 20, 9, 5), now), '09:05');
    expect(notificationTime(DateTime(2026, 11, 12, 9, 5), now), '12 Nov');
    expect(notificationTime(DateTime(2025, 11, 12, 9, 5), now), '12 Nov 2025');
  });

  test('a notification reads from a database row and can be marked read', () {
    final n = AppNotification.fromJson({
      'id': 'n1',
      'choir_id': 'c1',
      'kind': 'event',
      'title': 'New event',
      'body': 'Rehearsal - 22 Nov 2026',
      'ref_id': 'e1',
      'created_at': '2026-11-20T10:00:00Z',
      'read_at': null,
    });
    expect(n.isRead, isFalse);
    expect(n.body, 'Rehearsal - 22 Nov 2026');
    final read = n.markedRead();
    expect(read.isRead, isTrue);
    expect(read.id, 'n1');
  });
}
