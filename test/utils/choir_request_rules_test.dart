import 'package:choir_management_system/models/choir_registration_model.dart';
import 'package:choir_management_system/utils/choir_request_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('suggestAcronym', () {
    test('uses the initials and skips small linking words', () {
      expect(suggestAcronym('Kwaya ya Mtakatifu Elizabeth Burka'), 'KMEB');
      expect(suggestAcronym('Choir of the Presentation of the Lord'), 'CPL');
      expect(suggestAcronym('St. Peter Choir'), 'SPC');
    });

    test('gives nothing when the name has fewer than two initials', () {
      expect(suggestAcronym('Kwaya'), '');
      expect(suggestAcronym(''), '');
      expect(suggestAcronym('ya wa la'), '');
    });

    test('never goes past eight characters', () {
      expect(
        suggestAcronym(
          'Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota',
        ).length,
        8,
      );
    });
  });

  test('a choir name is 3 to 50 characters', () {
    expect(isValidChoirName('Ab'), isFalse);
    expect(isValidChoirName('  Ab  '), isFalse);
    expect(isValidChoirName('Kwaya'), isTrue);
    expect(isValidChoirName('x' * 50), isTrue);
    expect(isValidChoirName('x' * 51), isFalse);
  });

  group('ChoirRegistrationRequest', () {
    test('reads from a database row, with the requester joined in', () {
      final r = ChoirRegistrationRequest.fromJson({
        'id': 'r1',
        'requested_by': 'u1',
        'choir_name': 'Kwaya ya St. Anna',
        'acronym': 'KSA',
        'country': 'Tanzania',
        'diocese': 'Bukoba',
        'parish': '',
        'contact_phone': '0756660652',
        'message': 'We have 30 members',
        'status': 'pending',
        'created_at': '2026-11-24T08:00:00Z',
        'users': {'full_name': 'Neema Joseph', 'email': 'neema@x.org'},
      });
      expect(r.choirName, 'Kwaya ya St. Anna');
      expect(r.requesterName, 'Neema Joseph');
      expect(r.isPending, isTrue);
      expect(r.place, 'Bukoba, Tanzania');
      expect(r.choirId, isNull);
    });

    test('copes with a bare row', () {
      final r = ChoirRegistrationRequest.fromJson({
        'id': 'r2',
        'requested_by': 'u2',
        'choir_name': 'X',
        'created_at': 'not a date',
      });
      expect(r.status, 'pending');
      expect(r.place, '');
      expect(r.requesterName, '');
    });
  });
}
