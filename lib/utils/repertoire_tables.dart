import '../models/models.dart';

// ----------------------------------------------------------------------- CSV

/// Reads CSV text into rows of cells. Handles quoted cells (with commas,
/// quotes and line breaks inside), Windows line endings, a leading byte-order
/// mark, and the semicolons or tabs some spreadsheets use instead of commas.
List<List<String>> parseCsv(String input) {
  var text = input.startsWith('﻿') ? input.substring(1) : input;
  if (text.trim().isEmpty) return [];

  // The separator is whichever of , ; tab is most common in the first line,
  // outside quotes.
  final firstLine = text.split(RegExp(r'\r?\n')).first;
  var delimiter = ',';
  var best = -1;
  for (final candidate in const [',', ';', '\t']) {
    var inQuotes = false;
    var count = 0;
    for (final c in firstLine.split('')) {
      if (c == '"') inQuotes = !inQuotes;
      if (!inQuotes && c == candidate) count++;
    }
    if (count > best) {
      best = count;
      delimiter = candidate;
    }
  }

  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == delimiter) {
      endCell();
    } else if (c == '\n') {
      endRow();
    } else if (c == '\r') {
      // Part of \r\n; the \n ends the row.
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();

  return [
    for (final r in rows) [for (final c in r) _unprotect(c)],
  ];
}

/// Writes rows as CSV, with a byte-order mark so Excel reads accents
/// correctly.
String buildCsv(List<List<String>> rows) {
  String cell(String value) {
    final safe = _protect(value);
    final needsQuotes =
        safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r');
    return needsQuotes ? '"${safe.replaceAll('"', '""')}"' : safe;
  }

  return '﻿${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
}

/// A cell that starts with = + - or @ would be run as a formula by a
/// spreadsheet, so an apostrophe goes in front on the way out.
String _protect(String value) =>
    RegExp(r'^[=+\-@]').hasMatch(value) ? "'$value" : value;

/// And comes off again on the way in.
String _unprotect(String value) =>
    RegExp(r"^'[=+\-@]").hasMatch(value) ? value.substring(1) : value;

// --------------------------------------------------------------- Mass parts

String _letters(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

const _partWords = {
  'mass_setting': ['mass', 'massordinary', 'masssetting', 'ordinary', 'misa'],
  'entrance': [
    'entrance',
    'entranceantiphon',
    'entranceprocession',
    'processional',
    'opening',
    'mwanzo',
    'wimbowamwanzo',
  ],
  'kyrie': ['kyrie', 'lordhavemercy', 'bwanautuhurumie', 'utuhurumie'],
  'gloria': ['gloria', 'glorytogod', 'utukufu'],
  'psalm': ['psalm', 'responsorialpsalm', 'zaburi', 'zaburiyakatikati'],
  'acclamation': [
    'acclamation',
    'gospelacclamation',
    'alleluia',
    'aleluya',
    'shangilio',
  ],
  'creed': ['creed', 'nicenecreed', 'kanuniyaimani', 'imani'],
  'offertory': ['offertory', 'offering', 'matoleo', 'sadaka'],
  'sanctus': ['sanctus', 'holy', 'holyholyholy', 'mtakatifu'],
  'memorial': [
    'memorial',
    'memorialacclamation',
    'mysteryoffaith',
    'fumbolaimani',
  ],
  'our_father': ['ourfather', 'lordsprayer', 'babayetu'],
  'agnus_dei': ['agnusdei', 'lambofgod', 'mwanakondoo', 'mwanakondoowamungu'],
  'communion': ['communion', 'komunyo'],
  'presentation': [
    'presentationofgifts',
    'presentation',
    'gifts',
    'offeringofgifts',
    'vipaji',
  ],
  'tithes': ['tithes', 'tithe', 'zaka'],
  'post_communion': [
    'thanksgivingaftercommunion',
    'postcommunion',
    'shukranibaadayakomunyo',
  ],
  'thanksgiving': ['thanksgiving', 'shukrani'],
  'recessional': [
    'recessional',
    'closing',
    'exit',
    'kufunga',
    'wimbowakufunga',
  ],
  'hymn': ['hymn', 'sifa', 'wimbowasifa'],
};

/// The Mass part a typed name stands for ("Kyrie", "Wimbo wa Mwanzo",
/// "communion"...), or 'other' when it is not recognised.
String massPartKey(String text) {
  final t = _letters(text);
  if (t.isEmpty) return 'other';
  final stored = text.trim().toLowerCase().replaceAll(' ', '_');
  if (massParts.contains(stored)) return stored;
  for (final e in _partWords.entries) {
    if (e.value.contains(t)) return e.key;
  }
  return 'other';
}

/// Whether [text] was understood as a Mass part (as opposed to falling back
/// to "other").
bool massPartRecognised(String text) =>
    text.trim().isEmpty ||
    massPartKey(text) != 'other' ||
    _letters(text) == 'other' ||
    _letters(text) == 'nyingine';

// ------------------------------------------------------------- importing songs

/// What came out of reading a table of songs.
class SongImport {
  const SongImport({
    required this.songs,
    required this.duplicates,
    required this.withoutTitle,
    required this.unknownParts,
  });

  /// New songs, ready to save.
  final List<ChoirSong> songs;

  /// Rows left out because the choir already has that title and composer, or
  /// the file lists it twice.
  final int duplicates;

  /// Rows left out because they had no title.
  final int withoutTitle;

  /// Mass part names that were not recognised; those songs got "other".
  final Set<String> unknownParts;
}

const _titleNames = {
  'title',
  'song',
  'songtitle',
  'songtitleoriginal',
  'name',
  'wimbo',
  'jina',
  'jinalawimbo',
};
const _composerNames = {
  'composer',
  'author',
  'artist',
  'composerauthor',
  'writer',
  'mtunzi',
};
const _categoryNames = {
  'category',
  'part',
  'section',
  'masspart',
  'sehemu',
  'kategoria',
  'type',
};
const _languageNames = {'language', 'lugha'};
const _keyNames = {'key', 'musicalkey', 'funguo'};
const _rhythmNames = {'rhythm', 'timesignature', 'time', 'mdundo'};

/// Turns a table (with or without a header row) into songs. With a header the
/// columns are found by name: Title, Composer, Category (or Mass part),
/// Language and Key, in English or Swahili and in any order. Without one the
/// columns are read in that order.
SongImport parseSongRows(
  List<List<String>> rows, {
  required String choirId,
  Iterable<ChoirSong> existing = const [],
}) {
  var titleCol = 0,
      composerCol = 1,
      categoryCol = 2,
      languageCol = 3,
      keyCol = 4,
      rhythmCol = 5;
  var start = 0;

  if (rows.isNotEmpty) {
    final header = [for (final c in rows.first) _letters(c)];
    if (header.any(_titleNames.contains)) {
      int find(Set<String> names, int fallback) {
        final i = header.indexWhere(names.contains);
        return i < 0 ? -1 : i;
      }

      titleCol = find(_titleNames, 0);
      composerCol = find(_composerNames, -1);
      categoryCol = find(_categoryNames, -1);
      languageCol = find(_languageNames, -1);
      keyCol = find(_keyNames, -1);
      rhythmCol = find(_rhythmNames, -1);
      start = 1;
    }
  }

  String at(List<String> row, int col) =>
      col >= 0 && col < row.length ? row[col].trim() : '';

  final seen = {for (final s in existing) s.identity};
  final songs = <ChoirSong>[];
  final unknown = <String>{};
  var duplicates = 0;
  var withoutTitle = 0;

  for (final row in rows.skip(start)) {
    final title = at(row, titleCol);
    if (title.isEmpty) {
      withoutTitle++;
      continue;
    }
    final partText = at(row, categoryCol);
    if (!massPartRecognised(partText)) unknown.add(partText);

    final song = ChoirSong(
      id: '',
      choirId: choirId,
      title: title,
      composer: at(row, composerCol),
      category: massPartKey(partText),
      language: at(row, languageCol),
      musicalKey: normaliseKey(at(row, keyCol)),
      rhythm: at(row, rhythmCol),
    );
    if (!seen.add(song.identity)) {
      duplicates++;
      continue;
    }
    songs.add(song);
  }

  return SongImport(
    songs: songs,
    duplicates: duplicates,
    withoutTitle: withoutTitle,
    unknownParts: unknown,
  );
}

// ------------------------------------------------------------------ exporting

/// Our List as a table, with a header row. [partLabel] turns a Mass part key
/// into the name to show.
List<List<String>> songsToRows(
  List<ChoirSong> songs, {
  required String Function(String key) partLabel,
  List<String> headers = const [
    'Title',
    'Composer',
    'Category',
    'Language',
    'Key',
    'Rhythm',
  ],
}) => [
  headers,
  for (final s in songs)
    [
      s.title,
      s.composer,
      partLabel(s.category),
      s.language,
      s.musicalKey,
      s.rhythm,
    ],
];

/// A blank example for people to fill in and import.
List<List<String>> songsTemplateRows({
  List<String> headers = const [
    'Title',
    'Composer',
    'Category',
    'Language',
    'Key',
    'Rhythm',
  ],
}) => [
  headers,
  ['Bwana Utuhurumie', 'Fr. A. Composer', 'Kyrie', 'Swahili', 'G', '2/4'],
  ['Holy, Holy, Holy', '', 'Sanctus', 'English', 'C', '3/8'],
];

/// A service programme as a table: category, song, composer and key for each
/// part, in order. A "Led by" or "Notes" column is added only when at least
/// one part has something in it.
List<List<String>> programmeToRows(
  List<ProgrammeItem> items, {
  required String Function(String key) partLabel,
  List<String> headers = const ['Category', 'Song', 'Composer', 'Key'],
  String leaderHeader = 'Led by',
  String notesHeader = 'Notes',
}) {
  final ordered = [...items]..sort((a, b) => a.position.compareTo(b.position));
  final withLeader = ordered.any((i) => i.leader.trim().isNotEmpty);
  final withNotes = ordered.any((i) => i.notes.trim().isNotEmpty);
  // A part with several songs takes one row each; its name, leader and note
  // are written on the first row only.
  final rows = <List<String>>[];
  for (final i in ordered) {
    final songs = i.songs.isEmpty ? [null] : i.songs;
    for (var k = 0; k < songs.length; k++) {
      rows.add([
        k == 0 ? partLabel(i.part) : '',
        songs[k]?.title ?? '',
        songs[k]?.composer ?? '',
        songs[k]?.musicalKey ?? '',
        if (withLeader) k == 0 ? i.leader : '',
        if (withNotes) k == 0 ? i.notes : '',
      ]);
    }
  }
  return [
    [...headers, if (withLeader) leaderHeader, if (withNotes) notesHeader],
    ...rows,
  ];
}

/// The parts every new programme starts with.
List<ProgrammeItem> standardProgrammeItems() => [
  for (var i = 0; i < standardMassOrder.length; i++)
    ProgrammeItem(
      id: 'std-$i',
      programmeId: '',
      position: i,
      part: standardMassOrder[i],
    ),
];

/// Items renumbered 0, 1, 2... in their current order, after a drag or a
/// removal.
List<ProgrammeItem> renumbered(List<ProgrammeItem> items) => [
  for (var i = 0; i < items.length; i++) items[i].copyWith(position: i),
];
