/// A choir's own settings, as the database keeps them. A choir that has never
/// saved any behaves exactly as these defaults say.
class ChoirSettings {
  const ChoirSettings({
    this.graceMinutes = 15,
    this.remindEvents = true,
    this.eventReminderHours = 24,
    this.remindContributions = true,
    this.contributionReminderDays = 3,
  });

  /// Minutes of grace new attendance sessions start with.
  final int graceMinutes;
  final bool remindEvents;
  final int eventReminderHours;
  final bool remindContributions;
  final int contributionReminderDays;

  static const graceRange = (min: 5, max: 60);
  static const eventHourChoices = [3, 6, 12, 24, 48, 72];
  static const contributionDayChoices = [0, 1, 3, 5, 7, 14];

  factory ChoirSettings.fromJson(Map<String, dynamic> json) => ChoirSettings(
    graceMinutes: _int(
      json['grace_minutes'],
      15,
      graceRange.min,
      graceRange.max,
    ),
    remindEvents: json['remind_events'] != false,
    eventReminderHours: _int(json['event_reminder_hours'], 24, 1, 168),
    remindContributions: json['remind_contributions'] != false,
    contributionReminderDays: _int(
      json['contribution_reminder_days'],
      3,
      0,
      30,
    ),
  );

  ChoirSettings copyWith({
    int? graceMinutes,
    bool? remindEvents,
    int? eventReminderHours,
    bool? remindContributions,
    int? contributionReminderDays,
  }) => ChoirSettings(
    graceMinutes: graceMinutes ?? this.graceMinutes,
    remindEvents: remindEvents ?? this.remindEvents,
    eventReminderHours: eventReminderHours ?? this.eventReminderHours,
    remindContributions: remindContributions ?? this.remindContributions,
    contributionReminderDays:
        contributionReminderDays ?? this.contributionReminderDays,
  );

  @override
  bool operator ==(Object other) =>
      other is ChoirSettings &&
      other.graceMinutes == graceMinutes &&
      other.remindEvents == remindEvents &&
      other.eventReminderHours == eventReminderHours &&
      other.remindContributions == remindContributions &&
      other.contributionReminderDays == contributionReminderDays;

  @override
  int get hashCode => Object.hash(
    graceMinutes,
    remindEvents,
    eventReminderHours,
    remindContributions,
    contributionReminderDays,
  );
}

int _int(Object? v, int fallback, int min, int max) {
  final n = v is num ? v.toInt() : int.tryParse('$v');
  return n == null ? fallback : n.clamp(min, max);
}

/// The kinds of message a choir can keep its own wording for.
const messageTemplateKeys = [
  'event_reminder',
  'payment_due',
  'welcome',
  'announcement',
];

/// A template's subject and body.
class MessageTemplate {
  const MessageTemplate({
    required this.key,
    required this.subject,
    required this.body,
    this.custom = false,
  });

  final String key;
  final String subject;
  final String body;

  /// True when the choir wrote it; false for the built-in wording.
  final bool custom;
}

/// The built-in wording, used until a choir writes its own.
const builtInTemplates = {
  'event_reminder': MessageTemplate(
    key: 'event_reminder',
    subject: 'Reminder: rehearsal',
    body:
        'Dear members, this is a reminder about our coming event. Please arrive on time. God bless you.',
  ),
  'payment_due': MessageTemplate(
    key: 'payment_due',
    subject: 'Contribution due',
    body:
        'Dear members, please remember the contribution that is due. Thank you for your support.',
  ),
  'welcome': MessageTemplate(
    key: 'welcome',
    subject: 'Welcome to our choir',
    body:
        'Welcome! We are glad to have you with us. Please check the events and the programme, and ask the leaders if you need any help.',
  ),
  'announcement': MessageTemplate(
    key: 'announcement',
    subject: 'Announcement',
    body: 'Dear members, we would like to inform you that ',
  ),
};

/// Every template, the choir's own where it has written one and the built-in
/// wording for the rest, in a fixed order.
List<MessageTemplate> mergedTemplates(Map<String, MessageTemplate> custom) => [
  for (final k in messageTemplateKeys) custom[k] ?? builtInTemplates[k]!,
];

/// The translation key for a template's name.
String templateNameKey(String key) => switch (key) {
  'event_reminder' => 'settingsTemplateEventReminder',
  'payment_due' => 'settingsTemplatePaymentDue',
  'welcome' => 'settingsTemplateWelcomeMessage',
  _ => 'settingsTemplateGeneralAnnouncement',
};
