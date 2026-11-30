import 'package:choir_management_system/utils/registration_number.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RegistrationNumber.prefixFor', () {
    test('uses the first three letters in upper case', () {
      expect(RegistrationNumber.prefixFor('Holy Family'), 'HOL');
    });

    test('ignores digits and spaces at the start', () {
      expect(RegistrationNumber.prefixFor('  St. Mary'), 'STM');
    });

    test('falls back to CHR for short names', () {
      expect(RegistrationNumber.prefixFor('AB'), 'CHR');
      expect(RegistrationNumber.prefixFor(''), 'CHR');
    });
  });

  group('RegistrationNumber.next', () {
    test('starts at 001 for an empty choir', () {
      expect(RegistrationNumber.next('HOL', []), 'HOL001');
    });

    test('goes one past the highest number', () {
      expect(RegistrationNumber.next('HOL', ['HOL001', 'HOL002']), 'HOL003');
    });

    test('does not reuse a number after a member is removed', () {
      // HOL002 was removed, so two members are left. Counting them would
      // give HOL003, which is already taken.
      expect(RegistrationNumber.next('HOL', ['HOL001', 'HOL003']), 'HOL004');
    });

    test('ignores numbers with another prefix or custom text', () {
      expect(
        RegistrationNumber.next('HOL', ['XYZ009', 'custom', 'HOL002']),
        'HOL003',
      );
    });

    test('is case-insensitive and tolerates blanks', () {
      expect(
        RegistrationNumber.next('HOL', ['hol005', '', ' HOL001 ']),
        'HOL006',
      );
    });
  });
}
