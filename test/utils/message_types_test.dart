import 'package:choir_management_system/utils/message_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('people who may send messages can write every kind', () {
    expect(messageTypesFor(canSend: true), messageTypeValues);
  });

  test('anyone else can only start a discussion', () {
    expect(messageTypesFor(canSend: false), ['discussion']);
  });

  test('an official message being edited keeps showing its own kind', () {
    expect(messageTypesFor(canSend: false, current: 'urgent'), [
      'discussion',
      'urgent',
    ]);
    expect(messageTypesFor(canSend: false, current: 'discussion'), [
      'discussion',
    ]);
    expect(messageTypesFor(canSend: false, current: 'nonsense'), [
      'discussion',
    ]);
  });
}
