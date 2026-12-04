import 'package:choir_management_system/utils/choir_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a choir that has saved nothing behaves as before', () {
    const s = ChoirSettings();
    expect(s.graceMinutes, 15);
    expect(s.remindEvents, isTrue);
    expect(s.eventReminderHours, 24);
    expect(s.remindContributions, isTrue);
    expect(s.contributionReminderDays, 3);
  });

  test('values out of range are pulled back into it, bad ones fall back', () {
    final s = ChoirSettings.fromJson({
      'grace_minutes': 500,
      'event_reminder_hours': 0,
      'contribution_reminder_days': 'abc',
      'remind_events': false,
    });
    expect(s.graceMinutes, 60);
    expect(s.eventReminderHours, 1);
    expect(s.contributionReminderDays, 3);
    expect(s.remindEvents, isFalse);
    expect(s.remindContributions, isTrue);
  });

  test('copying changes only what is given, and equal settings are equal', () {
    const a = ChoirSettings();
    final b = a.copyWith(graceMinutes: 30);
    expect(b.graceMinutes, 30);
    expect(b.remindEvents, a.remindEvents);
    expect(a == const ChoirSettings(), isTrue);
    expect(a == b, isFalse);
  });

  test('every template has built-in wording and a name', () {
    for (final k in messageTemplateKeys) {
      final t = builtInTemplates[k]!;
      expect(t.subject.trim(), isNotEmpty);
      expect(t.body.trim(), isNotEmpty);
      expect(t.custom, isFalse);
      expect(templateNameKey(k), startsWith('settingsTemplate'));
    }
  });

  test('the choir\'s own wording replaces only the one it wrote', () {
    final merged = mergedTemplates({
      'welcome': const MessageTemplate(
        key: 'welcome',
        subject: 'Karibu',
        body: 'Karibu kwaya',
        custom: true,
      ),
    });
    expect(merged.map((t) => t.key), messageTemplateKeys);
    expect(merged.firstWhere((t) => t.key == 'welcome').subject, 'Karibu');
    expect(merged.firstWhere((t) => t.key == 'welcome').custom, isTrue);
    expect(merged.where((t) => t.custom), hasLength(1));
  });
}
