import 'package:choir_management_system/utils/choir_codes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normaliseAcronym', () {
    test('makes capitals and drops anything else', () {
      expect(normaliseAcronym('ktb'), 'KTB');
      expect(normaliseAcronym(' k-t b! '), 'KTB');
      expect(normaliseAcronym('St.Mary 2'), 'STMARY2');
    });

    test('stops at eight characters', () {
      expect(normaliseAcronym('abcdefghijkl'), 'ABCDEFGH');
    });

    test('an empty or symbol-only entry becomes empty', () {
      expect(normaliseAcronym(''), '');
      expect(normaliseAcronym('--'), '');
    });
  });

  group('isValidAcronym', () {
    test('accepts 2 to 8 letters or digits in any case', () {
      expect(isValidAcronym('KT'), isTrue);
      expect(isValidAcronym('ktb'), isTrue);
      expect(isValidAcronym('KTB2'), isTrue);
      expect(isValidAcronym('ABCDEFGH'), isTrue);
    });

    test('refuses too short, too long and symbols', () {
      expect(isValidAcronym(''), isFalse);
      expect(isValidAcronym('K'), isFalse);
      expect(isValidAcronym('ABCDEFGHI'), isFalse);
      expect(isValidAcronym('KT-B'), isFalse);
      expect(isValidAcronym('KT B'), isFalse);
    });
  });

  group('codes', () {
    test('pads the choir number to three and the member number to four', () {
      expect(choirCode('ktb', 1), 'KTB-001');
      expect(memberIdFor('KTB', 1, 1), 'KTB-001-0001');
      expect(memberIdFor('KTB', 1, 2), 'KTB-001-0002');
      expect(memberIdFor('KTB', 2, 1), 'KTB-002-0001');
      expect(memberIdFor('KMK', 1, 1), 'KMK-001-0001');
    });

    test('numbers past the padding keep every digit', () {
      expect(choirCode('KTB', 1000), 'KTB-1000');
      expect(memberIdFor('KTB', 12, 12345), 'KTB-012-12345');
      expect(padNumber(7, 3), '007');
      expect(padNumber(12345, 4), '12345');
    });
  });
}
