import 'package:choir_management_system/utils/certificate_signatories.dart';
import 'package:choir_management_system/utils/certificate_verify.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> member(
  String name, {
  String role = 'choir',
  String? position,
  List<String> extra = const [],
}) => {
  'role': role,
  'metadata': {
    if (position != null) 'position': position,
    if (extra.isNotEmpty) 'extra_roles': extra,
  },
  'users': {'full_name': name},
};

void main() {
  group('pickSignatories', () {
    test('finds the patron, chairperson and secretary', () {
      final names = pickSignatories([
        member('Neema'),
        member('Fr. John', role: 'patron'),
        member('Edward', role: 'leader', position: 'Chairperson'),
        member('Suzany', role: 'leader', position: 'Secretary'),
        member('Frank', role: 'leader', position: 'Treasurer'),
      ]);
      expect(names.patron, 'Fr. John');
      expect(names.chairperson, 'Edward');
      expect(names.secretary, 'Suzany');
    });

    test('counts a patron added as an extra role', () {
      final names = pickSignatories([
        member('Mama Rose', extra: ['patron']),
      ]);
      expect(names.patron, 'Mama Rose');
    });

    test('leaves a name empty when nobody holds the office', () {
      final names = pickSignatories([member('Neema')]);
      expect(names.patron, isEmpty);
      expect(names.chairperson, isEmpty);
      expect(names.secretary, isEmpty);
    });

    test('does not mistake the vice for the chairperson or secretary', () {
      final names = pickSignatories([
        member('Vera', role: 'leader', position: 'Vice-Chairperson'),
        member('Sam', role: 'leader', position: 'Vice-Secretary'),
      ]);
      expect(names.chairperson, isEmpty);
      expect(names.secretary, isEmpty);
    });

    test('ignores a member with no name', () {
      final names = pickSignatories([
        member('  ', role: 'patron'),
        member('Fr. John', role: 'patron'),
      ]);
      expect(names.patron, 'Fr. John');
    });
  });

  group('splitChoirName', () {
    test('splits the place off the end', () {
      final r = splitChoirName('Choir of the Presentation of the Lord - Burka');
      expect(r.name, 'Choir of the Presentation of the Lord');
      expect(r.place, 'Burka');
    });

    test('accepts an en dash and keeps earlier dashes in the name', () {
      final r = splitChoirName('Kwaya ya Tokeo la Bwana – Burka');
      expect(r.name, 'Kwaya ya Tokeo la Bwana');
      expect(r.place, 'Burka');
    });

    test('has no place when there is no separator', () {
      final r = splitChoirName('Gospel Voices');
      expect(r.name, 'Gospel Voices');
      expect(r.place, isEmpty);
    });

    test('does not split a hyphenated word', () {
      expect(splitChoirName('Sub-Saharan Voices').place, isEmpty);
    });
  });

  group('verification link', () {
    test('reads the code from the address', () {
      expect(
        verifyCodeFromUri(Uri.parse('https://x.org/?verify=0123456789ab')),
        '0123456789ab',
      );
    });

    test('has no code on an ordinary address or an empty one', () {
      expect(verifyCodeFromUri(Uri.parse('https://x.org/')), isNull);
      expect(verifyCodeFromUri(Uri.parse('https://x.org/?verify=')), isNull);
    });

    test('makes no link without a code', () {
      expect(certificateVerifyUrl(''), isNull);
    });
  });
}
