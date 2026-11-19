import 'package:choir_management_system/services/music_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

bool _isPdf(List<int> bytes) => String.fromCharCodes(bytes.take(5)) == '%PDF-';

void main() {
  test('draws a service programme', () async {
    final bytes = await buildProgrammePdf(
      choirName: 'Choir of the Presentation of the Lord - Burka',
      title: 'Sunday Mass',
      details: ['20 Nov 2026', '09:00', 'St. Peter Church'],
      notes: 'Rehearsal on Friday at 5pm.',
      rows: [
        ['No.', 'Part', 'Song', 'Led by', 'Notes'],
        ['1', 'Entrance', 'Tuingie Nyumbani', 'Neema', ''],
        ['2', 'Gloria', 'Utukufu', 'Edward', 'Slow'],
      ],
    );
    expect(_isPdf(bytes), isTrue);
  });

  test('flows a long programme onto more pages', () async {
    final bytes = await buildProgrammePdf(
      choirName: 'Kwaya',
      title: 'Long service',
      details: const [],
      notes: '',
      rows: [
        ['No.', 'Part', 'Song', 'Led by', 'Notes'],
        for (var i = 1; i <= 120; i++)
          ['$i', 'Hymn', 'Song $i', 'Someone', 'note'],
      ],
    );
    expect(_isPdf(bytes), isTrue);
  });

  test('draws the song list, empty or full', () async {
    final head = ['Title', 'Composer', 'Category', 'Language', 'Key'];
    final empty = await buildSongListPdf(
      choirName: 'Kwaya',
      title: 'Our List',
      rows: [head],
    );
    final full = await buildSongListPdf(
      choirName: 'Kwaya',
      title: 'Our List',
      rows: [
        head,
        for (var i = 0; i < 80; i++)
          ['Song $i', 'Composer', 'Gloria', 'Swahili', 'G'],
      ],
    );
    expect(_isPdf(empty), isTrue);
    expect(_isPdf(full), isTrue);
    expect(full.length, greaterThan(empty.length));
  });
}
