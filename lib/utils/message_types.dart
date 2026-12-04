/// The kinds of message, as the database stores them.
const messageTypeValues = ['announcement', 'discussion', 'reminder', 'urgent'];

/// Which kinds a person may choose when writing a message. Anyone in the
/// choir can start a discussion; announcements, reminders and urgent notices
/// are official, so they need the right to send messages (the database
/// refuses them otherwise). A message already of an official kind keeps
/// showing it while it is edited.
List<String> messageTypesFor({required bool canSend, String? current}) {
  if (canSend) return messageTypeValues;
  return [
    'discussion',
    if (current != null &&
        current != 'discussion' &&
        messageTypeValues.contains(current))
      current,
  ];
}
