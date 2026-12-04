import 'package:choir_management_system/utils/password_reset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> calls;
  var codeIsGood = true;
  var passwordIsGood = true;

  PasswordReset build() => PasswordReset(
    verifyCode: (email, code) async {
      calls.add('verify $email $code');
      if (!codeIsGood) throw Exception('bad code');
    },
    updatePassword: (password) async {
      calls.add('update $password');
      if (!passwordIsGood) throw Exception('weak password');
    },
    signOut: () async => calls.add('signOut'),
  );

  setUp(() {
    calls = [];
    codeIsGood = true;
    passwordIsGood = true;
  });

  Future<void> submit(PasswordReset reset, String password) =>
      reset.submit(email: 'a@b.com', code: ' 123456 ', password: password);

  test('checks the code, changes the password and signs out', () async {
    final reset = build();
    await submit(reset, 'new1');
    expect(calls, ['verify a@b.com 123456', 'update new1', 'signOut']);
    expect(reset.codeAccepted, isFalse);
  });

  test('a wrong code changes nothing', () async {
    codeIsGood = false;
    final reset = build();
    await expectLater(submit(reset, 'new1'), throwsException);
    expect(calls, ['verify a@b.com 123456']);
    expect(reset.codeAccepted, isFalse);
  });

  test('a refused password can be retried without a new code', () async {
    passwordIsGood = false;
    final reset = build();
    await expectLater(submit(reset, 'old1'), throwsException);
    expect(reset.codeAccepted, isTrue);

    passwordIsGood = true;
    await submit(reset, 'new2');
    expect(calls, [
      'verify a@b.com 123456',
      'update old1',
      'update new2',
      'signOut',
    ]);
  });

  test('leaving part way signs out; leaving earlier does nothing', () async {
    final reset = build();
    await reset.abandon();
    expect(calls, isEmpty);

    passwordIsGood = false;
    await expectLater(submit(reset, 'old1'), throwsException);
    await reset.abandon();
    expect(calls.last, 'signOut');
    expect(reset.codeAccepted, isFalse);
  });
}
