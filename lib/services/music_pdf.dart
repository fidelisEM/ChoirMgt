import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_fonts.dart';

/// Set at the start of building each PDF; see [PdfFonts].
PdfFonts _fonts = PdfFonts.fallback;

final _navy = PdfColor.fromInt(0xFF142B49);
final _gold = PdfColor.fromInt(0xFFC6A04A);
final _muted = PdfColor.fromInt(0xFF5B6B7F);
final _stripe = PdfColor.fromInt(0xFFFBF7EC);

pw.Widget _header(
  String choirName,
  String title,
  List<String> details,
  Uint8List? logo,
) {
  final text = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        choirName.toUpperCase(),
        style: pw.TextStyle(
          font: _fonts.bold,
          fontSize: 9,
          color: _gold,
          letterSpacing: 1.5,
        ),
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        title,
        style: pw.TextStyle(font: _fonts.bold, fontSize: 24, color: _navy),
      ),
      if (details.any((d) => d.isNotEmpty)) ...[
        pw.SizedBox(height: 4),
        pw.Text(
          details.where((d) => d.isNotEmpty).join('   |   '),
          style: pw.TextStyle(
            font: _fonts.regular,
            fontSize: 10.5,
            color: _muted,
          ),
        ),
      ],
    ],
  );

  pw.ImageProvider? image;
  if (logo != null) {
    try {
      image = pw.MemoryImage(logo);
    } catch (_) {
      image = null;
    }
  }

  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(child: text),
          if (image != null) ...[
            pw.SizedBox(width: 12),
            pw.SizedBox(
              width: 56,
              height: 56,
              child: pw.Image(image, fit: pw.BoxFit.contain),
            ),
          ],
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Container(height: 1.5, color: _gold),
      pw.SizedBox(height: 12),
    ],
  );
}

/// The programme table: a part with several songs is one block, with its name
/// on the first row only and one stripe and one gold line for the whole block.
pw.Widget _groupedTable(
  List<List<String>> rows,
  Map<int, pw.TableColumnWidth> widths,
) {
  pw.Widget cell(String text, {bool header = false, bool bold = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: pw.Text(
          text,
          style: pw.TextStyle(
            font: header || bold ? _fonts.bold : _fonts.regular,
            fontSize: 10,
            color: header ? PdfColors.white : _navy,
          ),
        ),
      );

  var group = -1;
  final body = <pw.TableRow>[];
  for (var r = 1; r < rows.length; r++) {
    if (rows[r].isNotEmpty && rows[r][0].isNotEmpty) group++;
    final endsGroup =
        r == rows.length - 1 ||
        (rows[r + 1].isNotEmpty && rows[r + 1][0].isNotEmpty);
    body.add(
      pw.TableRow(
        decoration: pw.BoxDecoration(
          color: group.isOdd ? _stripe : null,
          border: endsGroup
              ? pw.Border(bottom: pw.BorderSide(color: _gold, width: 0.6))
              : null,
        ),
        children: [
          for (var c = 0; c < rows.first.length; c++)
            cell(c < rows[r].length ? rows[r][c] : '', bold: c == 0),
        ],
      ),
    );
  }

  return pw.Table(
    columnWidths: widths,
    children: [
      pw.TableRow(
        decoration: pw.BoxDecoration(color: _navy),
        children: [for (final h in rows.first) cell(h, header: true)],
      ),
      ...body,
    ],
  );
}

pw.Widget _table(
  List<List<String>> rows,
  Map<int, pw.TableColumnWidth> widths,
) {
  final head = rows.first;
  return pw.TableHelper.fromTextArray(
    headers: head,
    data: rows.skip(1).toList(),
    columnWidths: widths,
    headerStyle: pw.TextStyle(
      font: _fonts.bold,
      fontSize: 10,
      color: PdfColors.white,
    ),
    headerDecoration: pw.BoxDecoration(color: _navy),
    cellStyle: pw.TextStyle(font: _fonts.regular, fontSize: 10, color: _navy),
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
    cellAlignment: pw.Alignment.centerLeft,
    headerAlignment: pw.Alignment.centerLeft,
    oddRowDecoration: pw.BoxDecoration(color: _stripe),
    border: pw.TableBorder(
      bottom: pw.BorderSide(color: _gold, width: 0.6),
      horizontalInside: pw.BorderSide(color: _gold, width: 0.3),
    ),
  );
}

pw.Widget _footer(pw.Context context, String text) => pw.Container(
  alignment: pw.Alignment.centerRight,
  margin: const pw.EdgeInsets.only(top: 8),
  child: pw.Text(
    '$text   -   ${context.pageNumber}/${context.pagesCount}',
    style: pw.TextStyle(font: _fonts.regular, fontSize: 8, color: _muted),
  ),
);

/// A service programme as a printable page: the order of the service with the
/// song and who leads each part. [rows] has a header row first.
Future<Uint8List> buildProgrammePdf({
  required String choirName,
  required String title,
  required List<String> details,
  required String notes,
  required List<List<String>> rows,
  Uint8List? logo,
}) async {
  _fonts = await PdfFonts.load();
  final pdf = pw.Document(title: title, author: choirName, theme: _fonts.theme);
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 36),
      header: (_) => _header(choirName, title, details, logo),
      footer: (context) => _footer(context, choirName),
      build: (_) => [
        _groupedTable(rows, {
          0: const pw.FlexColumnWidth(2.4),
          1: const pw.FlexColumnWidth(3.2),
          2: const pw.FlexColumnWidth(2.4),
          3: const pw.FixedColumnWidth(48),
          4: const pw.FlexColumnWidth(2),
          5: const pw.FlexColumnWidth(2.4),
        }),
        if (notes.trim().isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text(
            notes.trim(),
            style: pw.TextStyle(
              font: _fonts.regular,
              fontSize: 11,
              color: _navy,
            ),
          ),
        ],
      ],
    ),
  );
  return pdf.save();
}

/// The choir's song list as a printable page. [rows] has a header row first.
Future<Uint8List> buildSongListPdf({
  required String choirName,
  required String title,
  required List<List<String>> rows,
  Uint8List? logo,
}) async {
  _fonts = await PdfFonts.load();
  final pdf = pw.Document(title: title, author: choirName, theme: _fonts.theme);
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 36),
      header: (_) => _header(choirName, title, ['${rows.length - 1}'], logo),
      footer: (context) => _footer(context, choirName),
      build: (_) => [
        _table(rows, {
          0: const pw.FlexColumnWidth(3.2),
          1: const pw.FlexColumnWidth(2.4),
          2: const pw.FlexColumnWidth(2),
          3: const pw.FlexColumnWidth(1.4),
          4: const pw.FixedColumnWidth(34),
          5: const pw.FixedColumnWidth(38),
        }),
      ],
    ),
  );
  return pdf.save();
}
