import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// A choir's logo as bytes, or null when it has none or cannot be fetched.
Future<Uint8List?> fetchLogoBytes(String? url) async {
  if (url == null || url.isEmpty) return null;
  try {
    final response = await http.get(Uri.parse(url));
    return response.statusCode == 200 ? response.bodyBytes : null;
  } catch (_) {
    return null;
  }
}
