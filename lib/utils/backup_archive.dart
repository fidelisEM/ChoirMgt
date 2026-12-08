import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// One value in a CSV cell: text as it is, nested data as JSON, nothing as an
/// empty cell. Cells with a comma, a quote or a line break are quoted.
String csvCell(Object? v) {
  final text = switch (v) {
    null => '',
    String s => s,
    num n => '$n',
    bool b => '$b',
    _ => jsonEncode(v),
  };
  return text.contains(RegExp(r'[",\n\r]'))
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}

/// Rows of records as CSV text: the columns are every key that appears, in the
/// order they first appear. An empty list gives an empty string.
String recordsToCsv(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) return '';
  final columns = <String>[];
  for (final r in rows) {
    for (final k in r.keys) {
      if (!columns.contains(k)) columns.add(k);
    }
  }
  final out = StringBuffer(columns.map(csvCell).join(','))..write('\n');
  for (final r in rows) {
    out
      ..write(columns.map((c) => csvCell(r[c])).join(','))
      ..write('\n');
  }
  return out.toString();
}

/// A ZIP of a choir's money records: one CSV for each table, a README with
/// what it is and when it was made, and a manifest of how many rows each file
/// holds, so a missing or short file is noticed. [backup] is what the database
/// returned (`generated_at`, `choir`, `tables`).
Uint8List buildBackupArchive(Map<String, dynamic> backup) {
  final tables = Map<String, dynamic>.from(
    (backup['tables'] ?? const {}) as Map,
  );
  final choir = Map<String, dynamic>.from((backup['choir'] ?? const {}) as Map);
  final archive = Archive();
  final manifest = <List<String>>[
    ['file', 'rows'],
  ];

  void add(String name, String text) {
    final bytes = utf8.encode(text);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  final names = tables.keys.toList()..sort();
  for (final name in names) {
    final rows = [
      for (final r in (tables[name] as List? ?? const []))
        Map<String, dynamic>.from(r as Map),
    ];
    add('$name.csv', recordsToCsv(rows));
    manifest.add(['$name.csv', '${rows.length}']);
  }

  add('manifest.csv', manifest.map((r) => r.map(csvCell).join(',')).join('\n'));
  add(
    'README.txt',
    [
      'Money records of ${choir['name'] ?? ''}',
      [
        choir['parish'],
        choir['diocese'],
        choir['country'],
      ].where((x) => x != null && '$x'.isNotEmpty).join(', '),
      'Made on ${backup['generated_at'] ?? ''}',
      '',
      'Every file is a table in CSV form (open it in a spreadsheet).',
      'manifest.csv lists how many rows each file should hold.',
      'Nothing here is changed or deleted by making this copy.',
      'Amounts are in the currency of each row; they are never added across',
      'currencies. payments.status is completed or refunded (reversed).',
      'audit_trail.csv is the record of who did what, and when.',
    ].join('\n'),
  );
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}
