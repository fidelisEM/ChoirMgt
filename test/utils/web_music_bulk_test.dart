import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:choir_management_system/models/web_music_search_result.dart';
import 'package:choir_management_system/utils/web_music_bulk.dart';
import 'package:flutter_test/flutter_test.dart';

WebMusicSearchResult song(String title) => WebMusicSearchResult(
  title: title,
  sourceUrl: 'https://site/$title',
  pdfUrl: 'https://site/$title.pdf',
);

Uint8List bytes(String s) => Uint8List.fromList(s.codeUnits);

void main() {
  group('saving many at once', () {
    test('every song is accounted for, in order, with progress', () async {
      final seen = <String>[];
      final progress = <String>[];
      final r = await saveManyWebSongs(
        [song('A'), song('B'), song('C'), song('D')],
        (s) async {
          seen.add(s.title);
          return switch (s.title) {
            'A' => BulkOutcome.saved,
            'B' => BulkOutcome.alreadyThere,
            'C' => BulkOutcome.failed,
            _ => BulkOutcome.saved,
          };
        },
        onProgress: (d, t) => progress.add('$d/$t'),
      );
      expect(seen, ['A', 'B', 'C', 'D']);
      expect(r.saved, ['A', 'D']);
      expect(r.alreadyThere, ['B']);
      expect(r.failed, ['C']);
      expect(r.notTried, isEmpty);
      expect(r.total, 4);
      expect(progress, ['0/4', '1/4', '2/4', '3/4', '4/4']);
    });

    test('a song that throws fails alone and the rest go on', () async {
      final r = await saveManyWebSongs([song('A'), song('B')], (s) async {
        if (s.title == 'A') throw Exception('network');
        return BulkOutcome.saved;
      });
      expect(r.failed, ['A']);
      expect(r.saved, ['B']);
    });

    test('stopping leaves the rest untouched and says which', () async {
      var stop = false;
      final tried = <String>[];
      final r = await saveManyWebSongs([song('A'), song('B'), song('C')], (
        s,
      ) async {
        tried.add(s.title);
        if (s.title == 'A') stop = true;
        return BulkOutcome.saved;
      }, cancelled: () => stop);
      expect(tried, ['A']);
      expect(r.saved, ['A']);
      expect(r.notTried, ['B', 'C']);
      expect(r.stopped, isTrue);
    });

    test('nothing to save is an empty, finished summary', () async {
      final r = await saveManyWebSongs([], (s) async => BulkOutcome.saved);
      expect(r.total, 0);
      expect(r.stopped, isFalse);
    });
  });

  group('the zip', () {
    List<String> names(Uint8List zip) =>
        ZipDecoder().decodeBytes(zip).files.map((f) => f.name).toList();

    test('each song becomes a named PDF, and a MIDI when it has one', () {
      final zip = zipSongFiles([
        SongFiles(title: 'Ave Maria!', pdf: bytes('pdf1'), midi: bytes('mid1')),
        SongFiles(title: 'Gloria', pdf: bytes('pdf2')),
      ]);
      expect(names(zip!), ['ave-maria.pdf', 'ave-maria.mid', 'gloria.pdf']);
    });

    test('the files hold what was fetched', () {
      final zip = zipSongFiles([SongFiles(title: 'A', pdf: bytes('hello'))])!;
      final file = ZipDecoder().decodeBytes(zip).files.single;
      expect(String.fromCharCodes(file.content as List<int>), 'hello');
    });

    test('songs with the same title do not overwrite each other', () {
      final zip = zipSongFiles([
        SongFiles(title: 'Same', pdf: bytes('1')),
        SongFiles(title: 'Same', pdf: bytes('2')),
        SongFiles(title: 'same', pdf: bytes('3')),
      ]);
      expect(names(zip!), ['same.pdf', 'same-2.pdf', 'same-3.pdf']);
    });

    test('songs with no file are left out, and none at all gives null', () {
      expect(zipSongFiles([const SongFiles(title: 'Empty')]), isNull);
      expect(zipSongFiles([]), isNull);
      final zip = zipSongFiles([
        const SongFiles(title: 'Empty'),
        SongFiles(title: 'Real', pdf: bytes('x')),
      ]);
      expect(names(zip!), ['real.pdf']);
    });

    test('odd titles still make a usable file name', () {
      expect(safeSongFileName('  Hallelujah / Ameni  '), 'hallelujah-ameni');
      expect(safeSongFileName('???'), 'song');
      expect(safeSongFileName('Mungu Wetu 2'), 'mungu-wetu-2');
    });
  });
}
