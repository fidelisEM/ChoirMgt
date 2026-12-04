/// Finishes a password reset with the code from the email.
///
/// A code works only once, so after it is accepted a refused password (too
/// weak, or the same as before) can be tried again without a new code.
class PasswordReset {
  PasswordReset({
    required this.verifyCode,
    required this.updatePassword,
    required this.signOut,
  });

  final Future<void> Function(String email, String code) verifyCode;
  final Future<void> Function(String password) updatePassword;
  final Future<void> Function() signOut;

  String? _verifiedEmail;

  /// Whether a code was accepted and the password is still to be changed.
  /// The person is signed in while this is true.
  bool get codeAccepted => _verifiedEmail != null;

  /// Throws what [verifyCode] or [updatePassword] throw. On success the
  /// person is signed out, to sign in with the new password.
  Future<void> submit({
    required String email,
    required String code,
    required String password,
  }) async {
    if (_verifiedEmail != email) {
      await verifyCode(email, code.trim());
      _verifiedEmail = email;
    }
    await updatePassword(password);
    await _end();
  }

  /// Signs out if the person leaves after the code was accepted.
  Future<void> abandon() async {
    if (codeAccepted) await _end();
  }

  Future<void> _end() async {
    _verifiedEmail = null;
    try {
      await signOut();
    } catch (_) {
      // The local session is cleared either way.
    }
  }
}
