import '../models/models.dart';

/// A programme as a plain message for WhatsApp, email or a text note: the
/// service, then each part with its songs. Asterisks make the headings bold
/// in WhatsApp and are harmless elsewhere.
String programmeMessage({
  required String choirName,
  required String title,
  required List<String> details,
  required List<ProgrammeItem> items,
  required String Function(String key) partLabel,
  String notes = '',
  String leaderLabel = 'Led by',
}) {
  final ordered = [...items]..sort((a, b) => a.position.compareTo(b.position));
  final out = StringBuffer();

  out.writeln('*${choirName.trim()}*');
  out.writeln('*${title.trim()}*');
  final when = details.where((d) => d.trim().isNotEmpty).join(' | ');
  if (when.isNotEmpty) out.writeln(when);

  for (final item in ordered) {
    out.writeln();
    out.writeln('*${partLabel(item.part)}*');
    if (item.songs.isEmpty) {
      out.writeln('-');
    }
    for (var i = 0; i < item.songs.length; i++) {
      final s = item.songs[i];
      final extra = [
        if (s.composer.trim().isNotEmpty) s.composer.trim(),
        if (s.musicalKey.trim().isNotEmpty) s.musicalKey.trim(),
      ].join(', ');
      final number = item.songs.length > 1 ? '${i + 1}. ' : '';
      out.writeln(
        '$number${s.title.trim()}${extra.isEmpty ? '' : ' ($extra)'}',
      );
    }
    if (item.leader.trim().isNotEmpty) {
      out.writeln('$leaderLabel: ${item.leader.trim()}');
    }
    if (item.notes.trim().isNotEmpty) out.writeln('_${item.notes.trim()}_');
  }

  if (notes.trim().isNotEmpty) {
    out.writeln();
    out.writeln(notes.trim());
  }
  return out.toString().trimRight();
}
