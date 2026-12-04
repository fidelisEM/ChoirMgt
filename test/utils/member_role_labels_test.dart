import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/member_role_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('extraRolesFromMetadata', () {
    test('reads the extra roles in order', () {
      expect(
        extraRolesFromMetadata({
          'extra_roles': ['admin', 'trainer'],
        }),
        [MemberRole.admin, MemberRole.trainer],
      );
    });

    test('ignores unknown names', () {
      expect(
        extraRolesFromMetadata({
          'extra_roles': ['admin', 'wizard'],
        }),
        [MemberRole.admin],
      );
    });

    test('is empty when there is nothing usable', () {
      expect(extraRolesFromMetadata(null), isEmpty);
      expect(extraRolesFromMetadata({'position': 'secretary'}), isEmpty);
      expect(extraRolesFromMetadata({'extra_roles': 'admin'}), isEmpty);
    });
  });
}
