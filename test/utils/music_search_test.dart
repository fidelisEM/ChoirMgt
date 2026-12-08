import 'package:choir_management_system/utils/music_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('commas and brackets stay inside the quoted value', () {
    expect(
      musicSearchFilter('Bwana, (utuhurumie)'),
      'title.ilike."%Bwana, (utuhurumie)%",'
      'artist.ilike."%Bwana, (utuhurumie)%",'
      'lyrics.ilike."%Bwana, (utuhurumie)%"',
    );
  });

  test('quotes and wildcards are matched as text', () {
    expect(musicSearchFilter('a"b'), startsWith(r'title.ilike."%a\"b%"'));
    expect(musicSearchFilter('50%'), startsWith(r'title.ilike."%50\\%%"'));
  });
}
