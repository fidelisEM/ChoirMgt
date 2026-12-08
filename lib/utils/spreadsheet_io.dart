import 'dart:typed_data';

import 'package:excel/excel.dart';

/// A workbook with one sheet. The row at [headerRow] is styled as the table
/// heading (rows above it are a title and details), columns are sized to
/// their content, and with [groupFirstColumn] a first-column cell followed by
/// empty ones is merged down so a part with several songs reads as one block.
Uint8List encodeXlsx(
  String sheetName,
  List<List<String>> rows, {
  int headerRow = 0,
  bool groupFirstColumn = false,
}) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final sheet = excel[sheetName];

  final navy = ExcelColor.fromHexString('#142B49');
  final stripe = ExcelColor.fromHexString('#FBF7EC');
  final columns = rows.fold<int>(0, (n, r) => r.length > n ? r.length : n);

  CellIndex at(int c, int r) =>
      CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);

  // Which group each body row belongs to, to stripe alternate groups.
  var group = -1;
  final groupOf = <int, int>{};
  for (var r = headerRow + 1; r < rows.length; r++) {
    if (!groupFirstColumn || (rows[r].isNotEmpty && rows[r][0].isNotEmpty)) {
      group++;
    }
    groupOf[r] = group;
  }

  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < rows[r].length; c++) {
      final cell = sheet.cell(at(c, r));
      cell.value = TextCellValue(rows[r][c]);
      if (r == headerRow) {
        cell.cellStyle = CellStyle(
          bold: true,
          fontColorHex: ExcelColor.white,
          backgroundColorHex: navy,
          horizontalAlign: HorizontalAlign.Left,
          verticalAlign: VerticalAlign.Center,
        );
      } else if (r < headerRow) {
        cell.cellStyle = CellStyle(
          bold: r == 0,
          fontSize: r == 0 ? 16 : 11,
          fontColorHex: r == 0 ? navy : ExcelColor.fromHexString('#5B6B7F'),
        );
      } else {
        cell.cellStyle = CellStyle(
          bold: groupFirstColumn && c == 0,
          fontColorHex: navy,
          verticalAlign: VerticalAlign.Center,
          backgroundColorHex: (groupOf[r] ?? 0).isOdd
              ? stripe
              : ExcelColor.none,
        );
      }
    }
  }

  // Column widths from the longest text, within sensible limits.
  for (var c = 0; c < columns; c++) {
    var longest = 8;
    for (var r = headerRow; r < rows.length; r++) {
      if (c < rows[r].length && rows[r][c].length > longest) {
        longest = rows[r][c].length;
      }
    }
    sheet.setColumnWidth(c, (longest + 4).clamp(10, 48).toDouble());
  }

  if (groupFirstColumn) {
    var start = -1;
    for (var r = headerRow + 1; r <= rows.length; r++) {
      final startsNew =
          r == rows.length || (rows[r].isNotEmpty && rows[r][0].isNotEmpty);
      if (startsNew) {
        if (start >= 0 && r - 1 > start) {
          sheet.merge(at(0, start), at(0, r - 1));
        }
        start = r;
      }
    }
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
