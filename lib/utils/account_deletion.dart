/// Why the delete-account Edge Function did not delete an account.
class AccountDeletionException implements Exception {
  const AccountDeletionException(this.code);

  /// Reads the function's JSON reply, e.g. `{"code": "last_admin"}`.
  factory AccountDeletionException.fromDetails(Object? details) {
    final code = details is Map ? details['code'] : null;
    return AccountDeletionException(code is String ? code : 'delete_failed');
  }

  final String code;

  /// The translation key of the message to show.
  String get messageKey => switch (code) {
    'last_admin' => 'profileDeleteLastAdmin',
    'last_super_admin' => 'profileDeleteLastSuperAdmin',
    _ => 'profileAccountDeleteFailedRetry',
  };

  @override
  String toString() => 'AccountDeletionException($code)';
}
