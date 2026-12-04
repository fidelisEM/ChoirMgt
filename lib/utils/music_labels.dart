import 'package:flutter/widgets.dart';

import 'app_translations.dart';

/// The name of a Mass part (entrance, kyrie...) in the current language.
String massPartLabel(BuildContext context, String key) => context.tr('mp_$key');

/// A file name made from a title: letters and digits only, joined by dashes.
String fileSafe(String text) {
  final cleaned = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return cleaned.isEmpty ? 'file' : cleaned;
}
