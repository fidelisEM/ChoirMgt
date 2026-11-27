import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:choir_management_system/utils/backup_archive.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> sample() => {
  'generated_at': '2026-11-27T08:00:00Z',
  'choir': {
    'name': 'Burka Choir',
    'parish': 'Burka',
    'diocese': 'Arusha',
    'country': 'Tanzania',
  },
  'tables': {
    'payments': [
      {
        'id': 'p1',
        'amount': 5000,
        'currency': 'TZS',
        'reference': 'R, 1',
        'notes': 'said "paid"',
      },
      {
        'id': 'p2',
        'amount': 2500.5,
        'currency': 'USD',
        'reference': null,
        'extra': 'only here',
      },
    ],
    'audit_trail': [
      {
        'id': 1,
        'action': 'void',
        'details': {'reason': 'wrong member'},
      },
    ],
    'expenses': [],
  },
};

Map<String, String> unzip(List<int> bytes) => {
  for (final f in ZipDecoder().decodeBytes(bytes).files)
    f.name: utf8.decode(f.content as List<int>),
};

void main() {
  test('a cell with a comma, a quote or a line break is quoted', () {
    expect(csvCell('a,b'), '"a,b"');
    expect(csvCell('say "hi"'), '"say ""hi"""');
    expect(csvCell('two\nlines'), '"two\nlines"');
    expect(csvCell('plain'), 'plain');
    expect(csvCell(null), '');
    expect(csvCell(12.5), '12.5');
  });

  test('nested data is kept as JSON in one cell', () {
    expect(csvCell({'reason': 'x, y'}), '"{""reason"":""x, y""}"');
  });

  test('columns are every key in the order they first appear', () {
    final csv = recordsToCsv([
      {'a': 1, 'b': 2},
      {'a': 3, 'c': 4},
    ]);
    expect(csv.split('\n').first, 'a,b,c');
    expect(csv.split('\n')[2], '3,,4');
  });

  test('the archive has a file for every table, a manifest and a readme', () {
    final files = unzip(buildBackupArchive(sample()));
    expect(
      files.keys,
      containsAll([
        'payments.csv',
        'audit_trail.csv',
        'expenses.csv',
        'manifest.csv',
        'README.txt',
      ]),
    );
  });

  test('the manifest counts the rows so a short file is noticed', () {
    final files = unzip(buildBackupArchive(sample()));
    final rows = {
      for (final line in files['manifest.csv']!.split('\n').skip(1))
        line.split(',').first: line.split(',').last,
    };
    expect(rows['payments.csv'], '2');
    expect(rows['audit_trail.csv'], '1');
    expect(rows['expenses.csv'], '0');
  });

  test('what the database returned is in the files untouched', () {
    final files = unzip(buildBackupArchive(sample()));
    final lines = files['payments.csv']!.split('\n');
    expect(lines.first, 'id,amount,currency,reference,notes,extra');
    expect(lines[1], 'p1,5000,TZS,"R, 1","said ""paid""",');
    expect(lines[2], 'p2,2500.5,USD,,,only here');
    expect(files['audit_trail.csv'], contains('wrong member'));
  });

  test('the readme says whose records these are and when', () {
    final readme = unzip(buildBackupArchive(sample()))['README.txt']!;
    expect(readme, contains('Burka Choir'));
    expect(readme, contains('Burka, Arusha, Tanzania'));
    expect(readme, contains('2026-11-27'));
  });

  test('an empty backup still produces a readable archive', () {
    final files = unzip(buildBackupArchive({'tables': {}, 'choir': {}}));
    expect(files.keys, containsAll(['manifest.csv', 'README.txt']));
  });
}
