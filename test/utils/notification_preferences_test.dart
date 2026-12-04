import 'package:choir_management_system/utils/notification_info.dart';
import 'package:choir_management_system/utils/notification_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every kind the database writes has a known place', () {
    const essential = {
      'join_request',
      'join_approved',
      'join_rejected',
      'member_request',
      'request_in_review',
      'request_resolved',
      'request_rejected',
      'role_changed',
      'choir_request',
      'choir_request_approved',
      'choir_request_rejected',
    };
    for (final kind in notificationKinds) {
      final category = notificationCategory(kind);
      if (essential.contains(kind)) {
        expect(category, isNull, reason: '$kind is about your membership');
      } else {
        expect(
          notificationCategories,
          contains(category),
          reason: '$kind should belong to a category you can switch off',
        );
      }
    }
  });

  test('examples from each category', () {
    expect(notificationCategory('event_cancelled'), 'events');
    expect(notificationCategory('programme'), 'events');
    expect(notificationCategory('receipt_issued'), 'payments');
    expect(notificationCategory('community_announcement'), 'messages');
    expect(notificationCategory('community_reaction'), 'community');
    expect(notificationCategory('project_decided'), 'projects');
    expect(notificationCategory('something_new'), isNull);
  });

  test('anything not saved is on', () {
    final v = withDefaults({'events': false});
    expect(v['events'], isFalse);
    expect(v.keys, notificationCategories);
    expect(
      v.entries.where((e) => e.key != 'events').every((e) => e.value),
      isTrue,
    );
  });

  test('each category has an icon', () {
    for (final c in notificationCategories) {
      expect(notificationCategoryIcon(c), isNotNull);
    }
  });
}
