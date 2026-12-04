import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/repertoire_tables.dart';
import 'package:choir_management_system/utils/spreadsheet_io.dart';
import 'package:flutter_test/flutter_test.dart';

ChoirSong song(String title, {String composer = ''}) =>
    ChoirSong(id: 's', choirId: 'c', title: title, composer: composer);

void main() {
  group('parseCsv', () {
    test('reads simple rows', () {
      expect(parseCsv('a,b,c\n1,2,3'), [
        ['a', 'b', 'c'],
        ['1', '2', '3'],
      ]);
    });

    test('keeps commas, quotes and line breaks inside quoted cells', () {
      expect(parseCsv('"Hello, world","He said ""hi""","two\nlines"'), [
        ['Hello, world', 'He said "hi"', 'two\nlines'],
      ]);
    });

    test('copes with Windows line endings and a byte-order mark', () {
      expect(parseCsv('﻿Title,Key\r\nAve,G\r\n'), [
        ['Title', 'Key'],
        ['Ave', 'G'],
      ]);
    });

    test('drops blank rows', () {
      expect(parseCsv('a,b\n\n,\n1,2\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('reads semicolon and tab separated files', () {
      expect(parseCsv('Title;Key\nAve;G'), [
        ['Title', 'Key'],
        ['Ave', 'G'],
      ]);
      expect(parseCsv('Title\tKey\nAve\tG'), [
        ['Title', 'Key'],
        ['Ave', 'G'],
      ]);
    });

    test('an empty file has no rows', () {
      expect(parseCsv(''), isEmpty);
      expect(parseCsv('   \n'), isEmpty);
    });
  });

  group('buildCsv', () {
    test('quotes only the cells that need it', () {
      final csv = buildCsv([
        ['Title', 'Note'],
        ['Ave, Maria', 'She said "yes"'],
        ['Plain', 'two\nlines'],
      ]);
      expect(csv, contains('"Ave, Maria"'));
      expect(csv, contains('"She said ""yes"""'));
      expect(csv, contains('"two\nlines"'));
      expect(csv, contains('\r\nPlain,'));
    });

    test('round-trips through parseCsv', () {
      final rows = [
        ['Title', 'Composer'],
        ['Ave, Maria', 'J. "Jo" Smith'],
        ['Wimbo wa Mwanzo', ''],
        ['Two\nlines', 'x'],
      ];
      expect(parseCsv(buildCsv(rows)), rows);
    });

    test(
      'defuses cells a spreadsheet would run as a formula, and restores them',
      () {
        final csv = buildCsv([
          ['=SUM(A1)', '+1', '-2', '@x', 'ok'],
        ]);
        expect(csv, contains("'=SUM(A1)"));
        expect(parseCsv(csv), [
          ['=SUM(A1)', '+1', '-2', '@x', 'ok'],
        ]);
      },
    );
  });

  group('massPartKey', () {
    test('recognises English and Swahili names in any case or spacing', () {
      expect(massPartKey('Kyrie'), 'kyrie');
      expect(massPartKey('  ENTRANCE  '), 'entrance');
      expect(massPartKey('Wimbo wa Mwanzo'), 'entrance');
      expect(massPartKey('Lamb of God'), 'agnus_dei');
      expect(massPartKey('Responsorial Psalm'), 'psalm');
      expect(massPartKey('Komunyo'), 'communion');
      expect(massPartKey('Baba Yetu'), 'our_father');
    });

    test('accepts the stored keys', () {
      for (final key in massParts) {
        expect(massPartKey(key), key, reason: key);
      }
    });

    test('anything else is "other"', () {
      expect(massPartKey('Something odd'), 'other');
      expect(massPartKey(''), 'other');
    });

    test('says whether a name was understood', () {
      expect(massPartRecognised('Gloria'), isTrue);
      expect(massPartRecognised(''), isTrue);
      expect(massPartRecognised('Other'), isTrue);
      expect(massPartRecognised('Zzz'), isFalse);
    });
  });

  group('parseSongRows', () {
    test('finds the columns by name, in any order', () {
      final result = parseSongRows([
        ['Key', 'Title', 'Language', 'Composer', 'Category'],
        ['G', 'Bwana Utuhurumie', 'Swahili', 'Fr. A', 'Kyrie'],
      ], choirId: 'c');
      final s = result.songs.single;
      expect(s.title, 'Bwana Utuhurumie');
      expect(s.composer, 'Fr. A');
      expect(s.category, 'kyrie');
      expect(s.language, 'Swahili');
      expect(s.musicalKey, 'G Major');
    });

    test('reads Swahili headings', () {
      final result = parseSongRows([
        ['Wimbo', 'Mtunzi', 'Sehemu', 'Lugha', 'Funguo'],
        ['Utukufu', 'Mzee', 'Gloria', 'Kiswahili', 'D'],
      ], choirId: 'c');
      expect(result.songs.single.title, 'Utukufu');
      expect(result.songs.single.category, 'gloria');
      expect(result.songs.single.musicalKey, 'D Major');
    });

    test('reads columns in the usual order when there is no header', () {
      final result = parseSongRows([
        ['Ave Maria', 'Schubert', 'Hymn', 'Latin', 'Bb'],
      ], choirId: 'c');
      expect(result.songs.single.title, 'Ave Maria');
      expect(result.songs.single.category, 'hymn');
    });

    test('a file with only a title column works', () {
      final result = parseSongRows([
        ['Title'],
        ['One'],
        ['Two'],
      ], choirId: 'c');
      expect(result.songs.map((s) => s.title), ['One', 'Two']);
    });

    test('skips rows with no title, and counts them', () {
      final result = parseSongRows([
        ['Title', 'Composer'],
        ['', 'Nobody'],
        ['Real', ''],
      ], choirId: 'c');
      expect(result.songs.length, 1);
      expect(result.withoutTitle, 1);
    });

    test('skips songs the choir already has, and repeats within the file', () {
      final result = parseSongRows(
        [
          ['Title', 'Composer'],
          ['Ave Maria', 'Schubert'],
          ['ave maria', 'SCHUBERT'],
          ['Ave Maria', 'Bach'],
          ['New one', ''],
        ],
        choirId: 'c',
        existing: [song('Ave Maria', composer: 'Schubert')],
      );
      expect(result.songs.map((s) => s.title), ['Ave Maria', 'New one']);
      expect(result.songs.first.composer, 'Bach');
      expect(result.duplicates, 2);
    });

    test('reports Mass part names it did not understand', () {
      final result = parseSongRows([
        ['Title', 'Category'],
        ['A', 'Zzz'],
        ['B', 'Kyrie'],
      ], choirId: 'c');
      expect(result.unknownParts, {'Zzz'});
      expect(result.songs.first.category, 'other');
    });
  });

  group('a real schedule file', () {
    test('reads SECTION / RHYTHM / SONG TITLE (ORIGINAL) / COMPOSER', () {
      final result = parseSongRows([
        ['SECTION', 'RHYTHM', 'SONG TITLE (ORIGINAL)', 'COMPOSER'],
        ['MASS', '', 'Mass XI', 'Felician Nyundo'],
        ['ENTRANCE PROCESSION', '2/4', 'TAZAMA ANAKUJA KUHANI', ''],
        ['PRESENTATION OF GIFTS', '2/4', 'EE MUNGU BABA', ''],
        ['THANKSGIVING AFTER COMMUNION', '2/4', 'BWANA NAKUSHUKURU', ''],
        ['TITHES', '3/8', 'NDAMA WANONO', ''],
        ['THANKSGIVING', '3/8', 'WIMBO WANGU', 'Ray Ufunguo'],
        ['OFFERTORY', '2/4', '', 'MWIJAHUKI'],
      ], choirId: 'c');
      expect(result.songs.map((s) => s.category), [
        'mass_setting',
        'entrance',
        'presentation',
        'post_communion',
        'tithes',
        'thanksgiving',
      ]);
      expect(result.songs[1].rhythm, '2/4');
      expect(result.songs[4].rhythm, '3/8');
      expect(result.songs.first.composer, 'Felician Nyundo');
      expect(result.withoutTitle, 1);
      expect(result.unknownParts, isEmpty);
    });
  });

  group('keys and song codes', () {
    test('short keys become full names, other text is kept', () {
      expect(normaliseKey('G'), 'G Major');
      expect(normaliseKey('bb'), 'Bb Major');
      expect(normaliseKey('F# major'), 'F# Major');
      expect(normaliseKey('Am'), 'A Minor');
      expect(normaliseKey('c#min'), 'C# Minor');
      expect(normaliseKey('Dorian'), 'Dorian');
      expect(normaliseKey(''), '');
    });

    test('the key options are all valid names', () {
      expect(musicalKeys.length, 26);
      expect(musicalKeys.first, 'C Major');
      expect(musicalKeys.map(normaliseKey), musicalKeys);
    });

    test('a song code is the prefix and a padded number', () {
      expect(
        const ChoirSong(id: '', choirId: 'c', title: 't', songNo: 7).code,
        'KTB-007',
      );
      expect(
        const ChoirSong(id: '', choirId: 'c', title: 't', songNo: 123).code,
        'KTB-123',
      );
      expect(const ChoirSong(id: '', choirId: 'c', title: 't').code, '');
    });
  });

  test('an event song reads from the database row', () {
    final s = EventSong.fromJson({
      'id': 'e1',
      'event_id': 'ev',
      'position': 2,
      'song_id': null,
      'title': 'Sadaka Safi',
      'composer': 'Fubusa',
      'musical_key': 'F Major',
      'rhythm': '2/4',
    });
    expect(s.title, 'Sadaka Safi');
    expect(s.songId, isNull);
    expect(s.position, 2);
    expect(s.rhythm, '2/4');
  });

  group('exporting', () {
    test('songsToRows writes a header and one row per song', () {
      final rows = songsToRows([
        const ChoirSong(
          id: '1',
          choirId: 'c',
          title: 'Ave',
          composer: 'Bach',
          category: 'hymn',
          language: 'Latin',
          musicalKey: 'G',
          rhythm: '2/4',
        ),
      ], partLabel: (k) => k.toUpperCase());
      expect(rows, [
        ['Title', 'Composer', 'Category', 'Language', 'Key', 'Rhythm'],
        ['Ave', 'Bach', 'HYMN', 'Latin', 'G', '2/4'],
      ]);
    });

    test('an exported list imports back the same', () {
      final songs = [
        const ChoirSong(
          id: '1',
          choirId: 'c',
          title: 'Ave, Maria',
          composer: 'Schubert',
          category: 'communion',
          language: 'Latin',
          musicalKey: 'Bb',
        ),
      ];
      final csv = buildCsv(
        songsToRows(
          songs,
          partLabel: (k) => k == 'communion' ? 'Communion' : k,
        ),
      );
      final back = parseSongRows(parseCsv(csv), choirId: 'c').songs.single;
      expect(back.title, 'Ave, Maria');
      expect(back.category, 'communion');
      expect(back.musicalKey, 'Bb Major');
    });

    test('the template imports as two songs', () {
      final result = parseSongRows(songsTemplateRows(), choirId: 'c');
      expect(result.songs.length, 2);
      expect(result.unknownParts, isEmpty);
    });

    test('programmeToRows orders the parts: category, song, composer, key', () {
      final rows = programmeToRows([
        const ProgrammeItem(
          id: 'b',
          programmeId: 'p',
          position: 1,
          part: 'gloria',
          songs: [
            ProgrammeSong(title: 'Utukufu', composer: 'Mzee', musicalKey: 'Ab'),
          ],
        ),
        const ProgrammeItem(
          id: 'a',
          programmeId: 'p',
          position: 0,
          part: 'entrance',
          songs: [
            ProgrammeSong(
              title: 'Tuingie',
              composer: 'Bwana',
              musicalKey: 'C#',
            ),
          ],
        ),
      ], partLabel: (k) => k);
      expect(rows[0], ['Category', 'Song', 'Composer', 'Key']);
      expect(rows[1], ['entrance', 'Tuingie', 'Bwana', 'C#']);
      expect(rows[2], ['gloria', 'Utukufu', 'Mzee', 'Ab']);
    });

    test('a part with several songs takes a row for each', () {
      final rows = programmeToRows([
        const ProgrammeItem(
          id: 'a',
          programmeId: 'p',
          position: 0,
          part: 'offertory',
          leader: 'Neema',
          songs: [
            ProgrammeSong(
              title: 'Sadaka Safi',
              composer: 'Fubusa',
              musicalKey: 'F',
            ),
            ProgrammeSong(title: 'Twende Wote'),
          ],
        ),
        const ProgrammeItem(
          id: 'b',
          programmeId: 'p',
          position: 1,
          part: 'communion',
        ),
      ], partLabel: (k) => k);
      expect(rows.length, 4);
      expect(rows[1], ['offertory', 'Sadaka Safi', 'Fubusa', 'F', 'Neema']);
      expect(rows[2], ['', 'Twende Wote', '', '', '']);
      expect(rows[3], ['communion', '', '', '', '']);
    });

    test(
      'parts saved with one song still read, and several songs round-trip',
      () {
        final old = ProgrammeItem.fromJson({
          'id': '1',
          'programme_id': 'p',
          'position': 0,
          'part': 'gloria',
          'song_title': 'Utukufu',
          'composer': 'Mzee',
          'musical_key': 'D',
        });
        expect(old.songs.single.title, 'Utukufu');
        expect(old.songs.single.composer, 'Mzee');

        final many = ProgrammeItem.fromJson({
          'id': '2',
          'programme_id': 'p',
          'position': 1,
          'part': 'offertory',
          'songs': [
            const ProgrammeSong(title: 'A', songId: 's1').toJson(),
            const ProgrammeSong(title: 'B').toJson(),
            const ProgrammeSong(title: '  ').toJson(),
          ],
        });
        expect(many.songs.map((s) => s.title), ['A', 'B']);
        expect(many.songs.first.songId, 's1');
      },
    );

    test('a copied part keeps its songs, leader and place under a new id', () {
      const original = ProgrammeItem(
        id: 'real-uuid',
        programmeId: 'old-programme',
        position: 3,
        part: 'offertory',
        leader: 'Neema',
        notes: 'Slow',
        songs: [ProgrammeSong(title: 'Sadaka Safi', songId: 's1')],
      );
      final copy = original.withNewId('copy-3');
      expect(copy.id, 'copy-3');
      expect(copy.programmeId, '');
      expect(copy.part, 'offertory');
      expect(copy.position, 3);
      expect(copy.leader, 'Neema');
      expect(copy.songs.single.songId, 's1');
      expect(original.id, 'real-uuid');
    });

    test('Led by and Notes columns appear only when used', () {
      final rows = programmeToRows([
        const ProgrammeItem(
          id: 'a',
          programmeId: 'p',
          position: 0,
          part: 'kyrie',
          leader: 'Neema',
        ),
      ], partLabel: (k) => k);
      expect(rows[0], ['Category', 'Song', 'Composer', 'Key', 'Led by']);
      expect(rows[1].last, 'Neema');
    });

    test('a new programme starts with the usual Mass order', () {
      final items = standardProgrammeItems();
      expect(items.length, 14);
      expect(items.first.part, 'entrance');
      expect(items.last.part, 'recessional');
      expect(items.every((i) => massParts.contains(i.part)), isTrue);
      expect(items.map((i) => i.id).toSet().length, 14);
    });

    test('renumbered gives 0, 1, 2 in the current order', () {
      final items = [
        const ProgrammeItem(id: 'x', programmeId: 'p', position: 5),
        const ProgrammeItem(id: 'y', programmeId: 'p', position: 9),
      ];
      expect(renumbered(items).map((i) => i.position), [0, 1]);
      expect(renumbered(items).map((i) => i.id), ['x', 'y']);
    });
  });

  group('Excel files', () {
    test('write and read back the same table', () {
      final rows = [
        ['Title', 'Composer', 'Key'],
        ['Ave Maria', 'Schubert', 'Bb'],
        ['Wimbo wa Mwanzo', '', 'G'],
        ['Accents: é ñ ü', 'x', ''],
      ];
      final bytes = encodeXlsx('Our List', rows);
      expect(bytes.length, greaterThan(500));
      final back = decodeXlsx(bytes);
      expect(back.length, rows.length);
      expect(back[1], ['Ave Maria', 'Schubert', 'Bb']);
      expect(back[2][0], 'Wimbo wa Mwanzo');
      expect(back[3][0], 'Accents: é ñ ü');
    });

    test(
      'a styled programme sheet keeps every value and merges a part\'s songs',
      () {
        final rows = [
          ['Sunday Mass'],
          ['22 November 2026'],
          <String>[],
          ['Category', 'Song', 'Composer', 'Key'],
          ['Offertory', 'Sadaka Safi', 'Fubusa', 'F'],
          ['', 'Twende Wote', 'Mkasa', 'G'],
          ['Communion', 'Kama Ayala', '', 'C'],
        ];
        final bytes = encodeXlsx(
          'Programme',
          rows,
          headerRow: 3,
          groupFirstColumn: true,
        );
        final back = decodeXlsx(bytes);
        expect(back.first.first, 'Sunday Mass');
        expect(back.any((r) => r.contains('Twende Wote')), isTrue);
        expect(back.last, ['Communion', 'Kama Ayala', '', 'C']);
      },
    );

    test('an exported list imports from the workbook', () {
      final bytes = encodeXlsx('Our List', songsTemplateRows());
      final result = parseSongRows(decodeXlsx(bytes), choirId: 'c');
      expect(result.songs.length, 2);
      expect(result.songs.first.category, 'kyrie');
    });
  });
}
