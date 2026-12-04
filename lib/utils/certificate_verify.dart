import 'package:flutter/foundation.dart';

/// The address the app is served from, which the verification link points
/// at. Set it at build time with `--dart-define=PUBLIC_URL=https://...`; on
/// the web it falls back to the address the app is running on.
String certificatePublicBaseUrl() {
  const configured = String.fromEnvironment('PUBLIC_URL');
  if (configured.isNotEmpty) return configured.replaceAll(RegExp(r'/+$'), '');
  return kIsWeb ? Uri.base.origin : '';
}

/// The page that checks a certificate, or null when the app does not know its
/// own address (so no QR code can be made).
String? certificateVerifyUrl(String verifyCode) {
  final base = certificatePublicBaseUrl();
  if (base.isEmpty || verifyCode.isEmpty) return null;
  return '$base/?verify=$verifyCode';
}

/// The page that checks a receipt (the address in its QR code), or null when
/// the app does not know its own address.
String? receiptVerifyUrl(String verifyCode) {
  final base = certificatePublicBaseUrl();
  if (base.isEmpty || verifyCode.isEmpty) return null;
  return '$base/?receipt=$verifyCode';
}

/// The receipt code in the address the app was opened with, if it was opened
/// from a receipt's QR code.
String? receiptCodeFromUri(Uri uri) {
  final code = uri.queryParameters['receipt']?.trim();
  return code == null || code.isEmpty ? null : code;
}

/// The code in the address the app was opened with, if it was opened from a
/// certificate's QR code.
String? verifyCodeFromUri(Uri uri) {
  final code = uri.queryParameters['verify']?.trim();
  return code == null || code.isEmpty ? null : code;
}
