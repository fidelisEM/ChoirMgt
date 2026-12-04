import 'package:choir_management_system/utils/profile_changes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an unchanged email is not asked for again', () {
    final c = profileChanges(
      currentEmail: 'joy@choir.org',
      displayName: 'Joy',
      email: 'joy@choir.org',
    );
    expect(c.newEmail, isNull);
    expect(c.fields, {'full_name': 'Joy'});
  });

  test('the same email in another case or with spaces is the same email', () {
    expect(
      profileChanges(
        currentEmail: 'joy@choir.org',
        email: '  JOY@Choir.org ',
      ).newEmail,
      isNull,
    );
  });

  test('a different email is asked for, and never written to the profile', () {
    final c = profileChanges(
      currentEmail: 'joy@choir.org',
      displayName: 'Joy',
      email: ' new@choir.org ',
    );
    expect(c.newEmail, 'new@choir.org');
    expect(c.fields.containsKey('email'), isFalse);
  });

  test('a blank or missing email changes nothing', () {
    expect(profileChanges(currentEmail: 'a@b.c', email: '  ').newEmail, isNull);
    expect(profileChanges(currentEmail: 'a@b.c').newEmail, isNull);
    expect(
      profileChanges(currentEmail: null, email: 'a@b.c').newEmail,
      'a@b.c',
    );
  });

  test('only what was given is written, and text is trimmed', () {
    final c = profileChanges(
      currentEmail: 'a@b.c',
      displayName: ' Joy ',
      phoneNumber: ' +255700000000 ',
      profileImageUrl: 'http://img',
    );
    expect(c.fields, {
      'full_name': 'Joy',
      'phone_number': '+255700000000',
      'profile_image_url': 'http://img',
    });
    expect(profileChanges(currentEmail: 'a@b.c').isEmpty, isTrue);
    expect(profileChanges(currentEmail: 'a@b.c', phoneNumber: '').fields, {
      'phone_number': '',
    });
  });
}
