import 'package:choir_management_system/utils/account_deletion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String keyFor(Object? details) =>
      AccountDeletionException.fromDetails(details).messageKey;

  test('explains each refusal', () {
    expect(keyFor({'code': 'last_admin'}), 'profileDeleteLastAdmin');
    expect(keyFor({'code': 'last_super_admin'}), 'profileDeleteLastSuperAdmin');
  });

  test('anything else is a plain failure', () {
    for (final details in [
      null,
      'Function not found',
      {'code': 7},
      {'code': 'delete_failed'},
    ]) {
      expect(keyFor(details), 'profileAccountDeleteFailedRetry');
    }
  });
}
