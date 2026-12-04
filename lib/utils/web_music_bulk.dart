import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/web_music_search_result.dart';

/// What happened to one song in a bulk save.
enum BulkOutcome { saved, alreadyThere, failed }

/// The result of saving many songs at once. Every song is accounted for.
class BulkSaveSummary {
  const BulkSaveSummary({
    required this.saved,
    required this.alreadyThere,
    required this.failed,
    required this.notTried,
  });

  /// Titles newly added to the library.
  final List<String> saved;

  /// Titles that were already in the library, left as they were.
  final List<String> alreadyThere;

  /// Titles that could not be downloaded or stored.
  final List<String> failed;

  /// Titles left alone because the person stopped the run.
  final List<String> notTried;

  int get total =>
      saved.length + alreadyThere.length + failed.length + notTried.length;
  bool get stopped => notTried.isNotEmpty;
}

/// Saves [items] one after another, so the site and the storage are not
/// flooded, reporting progress and stopping cleanly when [cancelled] says so.
/// A song that fails does not stop the rest.
///
/// [save] returns what happened to one song; it is called at most once for
/// each. [onProgress] hears how many are done out of the total.
Future<BulkSaveSummary> saveManyWebSongs(
  List<WebMusicSearchResult> items,
  Future<BulkOutcome> Function(WebMusicSearchResult item) save, {
  void Function(int done, int total)? onProgress,
  bool Function()? cancelled,
}) async {
  final saved = <String>[];
  final already = <String>[];
  final failed = <String>[];
  final notTried = <String>[];
  onProgress?.call(0, items.length);
  for (var i = 0; i < items.length; i++) {
    if (cancelled?.call() ?? false) {
      notTried.addAll([for (final r in items.skip(i)) r.title]);
      break;
    }
    BulkOutcome outcome;
    try {
      outcome = await save(items[i]);
    } catch (_) {
      outcome = BulkOutcome.failed;
    }
    switch (outcome) {
      case BulkOutcome.saved:
        saved.add(items[i].title);
      case BulkOutcome.alreadyThere:
        already.add(items[i].title);
      case BulkOutcome.failed:
        failed.add(items[i].title);
    }
    onProgress?.call(i + 1, items.length);
  }
  return BulkSaveSummary(
    saved: saved,
    alreadyThere: already,
    failed: failed,
    notTried: notTried,
  );
}

/// A file name made of letters, digits and dashes; "song" when nothing is left.
String safeSongFileName(String title) {
  final base = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return base.isEmpty ? 'song' : base;
}

/// One song's files for a zip: its PDF and MIDI bytes, when it has them.
class SongFiles {
  const SongFiles({required this.title, this.pdf, this.midi});
  final String title;
  final Uint8List? pdf;
  final Uint8List? midi;
}

/// A zip of the songs' files, each named after its song. Two songs with the
/// same title get -2, -3 and so on instead of overwriting each other. Songs
/// with no file at all are left out. Null when nothing is left to put in.
Uint8List? zipSongFiles(List<SongFiles> songs) {
  final archive = Archive();
  final used = <String>{};
  String unique(String base, String ext) {
    var name = '$base.$ext';
    var n = 2;
    while (!used.add(name)) {
      name = '$base-$n.$ext';
      n++;
    }
    return name;
  }

  for (final s in songs) {
    final base = safeSongFileName(s.title);
    final pdf = s.pdf;
    final midi = s.midi;
    if (pdf != null && pdf.isNotEmpty) {
      archive.addFile(ArchiveFile(unique(base, 'pdf'), pdf.length, pdf));
    }
    if (midi != null && midi.isNotEmpty) {
      archive.addFile(ArchiveFile(unique(base, 'mid'), midi.length, midi));
    }
  }
  if (archive.isEmpty) return null;
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}
