import 'package:choir_management_system/utils/location_clusters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('spellings that differ only in case, spaces or punctuation group', () {
    final c = clusterLocations(['St. Mary', 'st  mary', 'St Mary', 'Burka']);
    expect(c, hasLength(1));
    expect(c.first.variants.toSet(), {'St. Mary', 'st  mary', 'St Mary'});
  });

  test('a place that is spelled one way has nothing to fix', () {
    expect(clusterLocations(['Burka', 'Burka', 'Usa River']), isEmpty);
  });

  test('countries and dioceses also group when one contains the other', () {
    final c = clusterLocations([
      'Tanzania',
      'Tanzania',
      'United Republic of Tanzania',
      'Kenya',
    ], allowContainment: true);
    expect(c, hasLength(1));
    expect(c.first.total, 3);
    expect(c.first.suggested, 'Tanzania');
  });

  test('parishes are not merged by containment', () {
    expect(
      clusterLocations(['Mary', 'St Mary'], allowContainment: false),
      isEmpty,
    );
  });

  test('the suggested spelling is the one most choirs use', () {
    final c = clusterLocations([
      'Dar es Salaam',
      'Dar es Salaam',
      'dar es salaam.',
    ]);
    expect(c.first.suggested, 'Dar es Salaam');
  });

  test('empty values are ignored', () {
    expect(clusterLocations(['', '  ', 'Burka']), isEmpty);
  });
}
