import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/community_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

DirectoryEntry person(String name, {String? voice}) =>
    DirectoryEntry(userId: name, fullName: name, voicePart: voice);

GalleryItem item(String album, {String id = 'i'}) => GalleryItem(
  id: id,
  choirId: 'c',
  kind: 'photo',
  uploadedBy: 'u',
  album: album,
);

void main() {
  final people = [
    person('Neema Charles', voice: 'soprano'),
    person('Edward Edwars', voice: 'tenor'),
    person('Emmanuel Katambala', voice: 'tenor'),
    person('Frank Joseph'),
  ];

  group('filterDirectory', () {
    test('keeps everyone with no filter', () {
      expect(filterDirectory(people).length, 4);
    });

    test('searches the name ignoring case', () {
      expect(filterDirectory(people, query: 'EDW').map((e) => e.fullName), [
        'Edward Edwars',
      ]);
    });

    test('narrows by voice part', () {
      expect(filterDirectory(people, voicePart: 'tenor').length, 2);
      expect(filterDirectory(people, voicePart: 'bass'), isEmpty);
    });

    test('combines both', () {
      expect(
        filterDirectory(
          people,
          query: 'em',
          voicePart: 'tenor',
        ).map((e) => e.fullName),
        ['Emmanuel Katambala'],
      );
    });
  });

  test('voicePartCounts counts only those with a part', () {
    expect(voicePartCounts(people), {'soprano': 1, 'tenor': 2});
  });

  test('groupByAlbum groups and orders the albums', () {
    final grouped = groupByAlbum([
      item('Retreat', id: '1'),
      item('Concert', id: '2'),
      item('Retreat', id: '3'),
    ]);
    expect(grouped.keys.toList(), ['Concert', 'Retreat']);
    expect(grouped['Retreat']!.length, 2);
  });

  group('galleryPath', () {
    test('starts with the choir folder and keeps a sane extension', () {
      expect(galleryPath('choir-1', 'abc', 'Photo.JPG'), 'choir-1/abc.jpg');
      expect(galleryPath('choir-1', 'abc', 'noextension'), 'choir-1/abc.jpg');
      expect(galleryPath('choir-1', 'abc', 'weird.../../x'), 'choir-1/abc.jpg');
    });
  });

  test('a certificate row reads its holder and choir', () {
    final c = CertificateModel.fromJson({
      'id': 'c1',
      'choir_id': 'ch',
      'user_id': 'u',
      'kind': 'appreciation',
      'title': 'Thank you',
      'issued_on': '2026-11-20',
      'certificate_no': 'CERT-2026-00001',
      'users': {'full_name': 'Neema'},
      'choirs': {'name': 'Kwaya'},
    });
    expect(c.holderName, 'Neema');
    expect(c.choirName, 'Kwaya');
    expect(c.certificateNo, 'CERT-2026-00001');
  });
}
