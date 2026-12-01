import 'constants.dart';

/// What a new password still needs, for ticking off as it is typed. The keys
/// are translation keys; the rules match Validators.password.
Map<String, bool> passwordChecks(String password, String confirm) => {
  'forgotPwdRuleLength': password.length >= AppConstants.minPasswordLength,
  'forgotPwdRuleLetter': RegExp(r'[a-zA-Z]').hasMatch(password),
  'forgotPwdRuleNumber': RegExp(r'[0-9]').hasMatch(password),
  'forgotPwdRuleMatch': password.isNotEmpty && password == confirm,
};
