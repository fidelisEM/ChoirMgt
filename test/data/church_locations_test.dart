import 'package:choir_management_system/data/church_locations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every country has a name and a flag', () {
    expect(churchCountries, isNotEmpty);
    for (final c in churchCountries) {
      expect(c['name'], isNotEmpty);
      expect(c['flag'], isNotEmpty);
    }
  });

  test('the countries with dioceses are all in the country list', () {
    final names = {for (final c in churchCountries) c['name']};
    for (final country in dioceseByCountry.keys) {
      expect(names, contains(country), reason: country);
    }
  });

  test('every diocese has a name and a type', () {
    for (final entry in dioceseByCountry.entries) {
      for (final d in entry.value) {
        expect(d['name'], isNotEmpty, reason: entry.key);
        expect(d['type'], isNotEmpty, reason: d['name']);
      }
    }
  });

  test('known parishes come only from real data', () {
    final us = knownParishesFor('United States', 'Archdiocese of New York');
    expect(us, isNotEmpty);
    expect(knownParishesFor('United States', 'Not a real diocese'), isEmpty);
    expect(knownParishesFor(null, 'Archdiocese of New York'), isEmpty);
    expect(knownParishesFor('United States', ''), isEmpty);
  });

  test('the choir form still offers its fallbacks', () {
    final custom = parishesFor(
      'Tanzania',
      'My own diocese',
      customDiocese: true,
    );
    expect(custom, contains('Cathedral Parish'));
    final listedButEmpty = parishesFor('United States', 'Not a real diocese');
    expect(listedButEmpty.first, startsWith('Parish data for this diocese'));
    expect(parishesFor('United States', 'Archdiocese of New York'), isNotEmpty);
    expect(parishesFor(null, null), isEmpty);
  });

  test('learned parishes are merged with the built-in ones', () {
    final merged = mergeParishLists(
      ['St. Peter', 'Holy Cross'],
      ['st. peter', 'Good Shepherd', '  '],
    );
    // No repeat (capitals ignored), alphabetical, blanks dropped.
    expect(merged, ['Good Shepherd', 'Holy Cross', 'St. Peter']);
  });

  test('the choir form notices are never treated as parishes', () {
    final notices = parishesFor('United States', 'Not a real diocese');
    expect(notices.every(isParishNotice), isTrue);
    expect(mergeParishLists(notices, ['Real Parish']), ['Real Parish']);
    expect(isParishNotice('Cathedral Parish'), isFalse);
  });
}
