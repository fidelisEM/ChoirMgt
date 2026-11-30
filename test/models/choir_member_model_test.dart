import 'package:choir_management_system/models/choir_member_model.dart';
import 'package:flutter_test/flutter_test.dart';

ChoirMemberModel member({String id = ''}) => ChoirMemberModel(
  id: id,
  userId: 'u1',
  choirId: 'c1',
  registrationNumber: 'HOL001',
  joinDate: DateTime(2026, 11, 1),
);

void main() {
  group('ChoirMemberModel.toInsertJson', () {
    test('leaves out an empty id so the database generates one', () {
      final json = member().toInsertJson();
      expect(json.containsKey('id'), isFalse);
      expect(json['user_id'], 'u1');
      expect(json['registration_number'], 'HOL001');
    });

    test('keeps an id that is set', () {
      expect(member(id: 'abc').toInsertJson()['id'], 'abc');
    });
  });
}
