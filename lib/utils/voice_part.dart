import 'package:flutter/widgets.dart';

import 'app_translations.dart';

/// The choir sections a member can sing in, as stored in the member's
/// metadata under `voice_part`.
const voiceParts = ['soprano', 'alto', 'tenor', 'bass'];

/// Reads the voice part out of a member's metadata, if it is a known one.
String? voicePartFromMetadata(Object? metadata) {
  if (metadata is! Map) return null;
  final part = metadata['voice_part'];
  return voiceParts.contains(part) ? part as String : null;
}

String voicePartLabel(BuildContext context, String part) {
  switch (part) {
    case 'soprano':
      return context.tr('voiceSoprano');
    case 'alto':
      return context.tr('voiceAlto');
    case 'tenor':
      return context.tr('voiceTenor');
    case 'bass':
      return context.tr('voiceBass');
    default:
      return part;
  }
}
