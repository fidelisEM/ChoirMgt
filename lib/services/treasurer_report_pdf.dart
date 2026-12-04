import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../utils/treasurer_report_sheet.dart';
import 'pdf_fonts.dart';

/// The treasurer's report as a PDF: the choir or unit, the period and
/// currency, then each table. It prints the same tables the screen shows.
Future<Uint8List> buildTreasurerReportPdf({
  required String title,
  required String subtitle,
  required List<ReportSection> sections,
  required String generated,
}) async {
  final fonts = await PdfFonts.load();
  final navy = PdfColor.fromInt(0xFF142B49);
  final gold = PdfColor.fromInt(0xFFC6A04A);
  final pdf = pw.Document(title: title, theme: fonts.theme);
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (c) => pw.Text(
        '$generated  ·  ${c.pageNumber}/${c.pagesCount}',
        style: pw.TextStyle(font: fonts.regular, fontSize: 8),
      ),
      build: (_) => [
        pw.Text(
          title,
          style: pw.TextStyle(font: fonts.bold, fontSize: 18, color: navy),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          subtitle,
          style: pw.TextStyle(font: fonts.regular, fontSize: 10),
        ),
        pw.SizedBox(height: 4),
        pw.Container(height: 1.2, color: gold),
        for (final s in sections) ...[
          pw.SizedBox(height: 14),
          pw.Text(
            s.title,
            style: pw.TextStyle(font: fonts.bold, fontSize: 12, color: navy),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headers: s.headers,
            data: s.rows,
            headerStyle: pw.TextStyle(
              font: fonts.bold,
              fontSize: 9,
              color: PdfColors.white,
            ),
            headerDecoration: pw.BoxDecoration(color: navy),
            cellStyle: pw.TextStyle(font: fonts.regular, fontSize: 9),
            border: pw.TableBorder.all(color: navy, width: 0.4),
            cellAlignments: {
              for (var i = 1; i < s.headers.length; i++)
                i: pw.Alignment.centerRight,
            },
          ),
        ],
      ],
    ),
  );
  return pdf.save();
}
