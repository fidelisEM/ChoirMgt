import 'dart:typed_data';

import 'package:excel/excel.dart';

/// A workbook with one sheet of text cells.
Uint8List encodeXlsx(String sheetName, List<List<String>> rows) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final sheet = excel[sheetName];
  for (final row in rows) {
    sheet.appendRow([for (final c in row) TextCellValue(c)]);
  }
  if (defaultSheet != null && defaultSheet != sheetName) {
    excel.delete(defaultSheet);
  }
  return Uint8List.fromList(excel.save() ?? const []);
}

/// The first sheet of a workbook as rows of text; empty rows are dropped.
List<List<String>> decodeXlsx(List<int> bytes) {
  final excel = Excel.decodeBytes(bytes);
  if (excel.tables.isEmpty) return [];
  final sheet = excel.tables.values.first;
  final rows = <List<String>>[];
  for (final row in sheet.rows) {
    final cells = [for (final d in row) _text(d?.value)];
    if (cells.any((c) => c.trim().isNotEmpty)) rows.add(cells);
  }
  return rows;
}

String _text(CellValue? value) {
  if (value == null) return '';
  if (value is TextCellValue) return value.value.text ?? value.toString();
  if (value is IntCellValue) return '${value.value}';
  if (value is DoubleCellValue) {
    final v = value.value;
    return v == v.roundToDouble() ? '${v.round()}' : '$v';
  }
  return value.toString();
}
