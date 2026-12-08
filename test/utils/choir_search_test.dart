import 'package:choir_management_system/models/choir_model.dart';
import 'package:choir_management_system/utils/choir_search.dart';
import 'package:flutter_test/flutter_test.dart';

ChoirModel choir({
  String name = 'Kwaya ya Mtakatifu Elizabeth',
  String description = '',
  String? acronym,
  int? number,
  String? country,
  String? diocese,
  String? parish,
}) => ChoirModel(
  id: 'c',
  name: name,
  description: description,
  leaderId: 'u',
  adminId: 'u',
  createdAt: DateTime(2026),
  acronym: acronym,
  choirNumber: number,
  country: country,
  diocese: diocese,
  parish: parish,
);

void main() {
  final c = choir(
    description: 'Sunday Mass choir',
    acronym: 'KME',
    number: 1,
    country: 'Tanzania',
    diocese: 'Archdiocese of Arusha',
    parish: 'Burka',
  );

  test('finds a choir by name, description, place, acronym or code', () {
    for (final q in [
      'elizabeth',
      'SUNDAY',
      'tanzania',
      'arusha',
      'burka',
      'kme',
      'KME-001',
    ]) {
      expect(choirMatchesQuery(c, q), isTrue, reason: q);
    }
  });

  test('an empty or blank search matches everything', () {
    expect(choirMatchesQuery(c, ''), isTrue);
    expect(choirMatchesQuery(c, '   '), isTrue);
  });

  test('something that is not there does not match', () {
    expect(choirMatchesQuery(c, 'zzz'), isFalse);
    expect(choirMatchesQuery(choir(), 'KME'), isFalse);
  });

  test('the place leaves out what is missing', () {
    expect(choirPlace(c), 'Burka, Archdiocese of Arusha, Tanzania');
    expect(choirPlace(choir(country: 'Kenya')), 'Kenya');
    expect(choirPlace(choir(parish: '  ')), '');
  });
}
