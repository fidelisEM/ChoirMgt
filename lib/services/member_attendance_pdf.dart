import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_fonts.dart';

/// A member's attendance as a one-table PDF. [rows] is the sheet from
/// `memberAttendanceSheet`: the identification rows, a blank row, the header
/// and then one row per record.
Future<Uint8List> buildMemberAttendancePdf({
  required String title,
  required List<List<String>> rows,
}) async {
  final fonts = await PdfFonts.load();
  final blank = rows.indexWhere((r) => r.isEmpty);
  final identity = rows.sublist(0, blank < 0 ? 0 : blank);
  final table = blank < 0 ? rows : rows.sublist(blank + 1);
  final pdf = pw.Document(title: title, theme: fonts.theme);
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Text(
          title,
          style: pw.TextStyle(
            font: fonts.bold,
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 10),
        for (final r in identity)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Row(
              children: [
                pw.SizedBox(
                  width: 90,
                  child: pw.Text(
                    r.first,
                    style: pw.TextStyle(font: fonts.bold),
                  ),
                ),
                pw.Text(r.length > 1 ? r[1] : ''),
              ],
            ),
          ),
        pw.SizedBox(height: 12),
        if (table.length > 1)
          pw.TableHelper.fromTextArray(
            headers: table.first,
            data: table.sublist(1),
            headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 11),
            cellStyle: const pw.TextStyle(fontSize: 11),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignment: pw.Alignment.centerLeft,
          ),
      ],
    ),
  );
  return pdf.save();
}
