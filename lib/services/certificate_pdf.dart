import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Draws a certificate on a landscape A4 page: a double border, the choir
/// name, the wording, the recipient, two signature lines and a seal.
Future<Uint8List> buildCertificatePdf({
  required String holderName,
  required String choirName,
  required String title,
  required String note,
  required String certificateNo,
  required DateTime issuedOn,
  String presentedTo = 'This certificate is proudly presented to',
  String signatureLeft = 'Chairperson',
  String signatureRight = 'Secretary',
}) async {
  final indigo = PdfColor.fromInt(0xFF4F46E5);
  final gold = PdfColor.fromInt(0xFFB8860B);
  final ink = PdfColor.fromInt(0xFF1F2937);
  final soft = PdfColor.fromInt(0xFF6B7280);
  final serif = pw.Font.times();
  final serifBold = pw.Font.timesBold();
  final serifItalic = pw.Font.timesItalic();
  final date = issuedOn.toString().split(' ').first;

  pw.Widget signature(String label) => pw.Column(
    children: [
      pw.Container(width: 160, height: 1, color: ink),
      pw.SizedBox(height: 5),
      pw.Text(
        label,
        style: pw.TextStyle(font: serif, fontSize: 11, color: soft),
      ),
    ],
  );

  pw.Widget diamond() => pw.Transform.rotate(
    angle: 0.785398,
    child: pw.Container(width: 7, height: 7, color: gold),
  );

  final pdf = pw.Document();
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: pw.EdgeInsets.zero,
      build: (context) => pw.Container(
        padding: const pw.EdgeInsets.all(22),
        child: pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(width: 5, color: indigo),
          ),
          padding: const pw.EdgeInsets.all(7),
          child: pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 1.2, color: gold),
            ),
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 44,
              vertical: 26,
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  children: [
                    pw.Text(
                      choirName.toUpperCase(),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        font: serifBold,
                        fontSize: 15,
                        color: indigo,
                        letterSpacing: 3,
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        pw.Container(width: 90, height: 1, color: gold),
                        pw.SizedBox(width: 8),
                        diamond(),
                        pw.SizedBox(width: 8),
                        pw.Container(width: 90, height: 1, color: gold),
                      ],
                    ),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text(
                      title,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        font: serifBold,
                        fontSize: 38,
                        color: indigo,
                      ),
                    ),
                    pw.SizedBox(height: 14),
                    pw.Text(
                      presentedTo,
                      style: pw.TextStyle(
                        font: serifItalic,
                        fontSize: 14,
                        color: soft,
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Container(
                      padding: const pw.EdgeInsets.only(
                        left: 30,
                        right: 30,
                        bottom: 4,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border(
                          bottom: pw.BorderSide(width: 1, color: gold),
                        ),
                      ),
                      child: pw.Text(
                        holderName,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          font: serifItalic,
                          fontSize: 34,
                          color: ink,
                        ),
                      ),
                    ),
                    if (note.isNotEmpty) ...[
                      pw.SizedBox(height: 14),
                      pw.Container(
                        width: 520,
                        child: pw.Text(
                          note,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            font: serif,
                            fontSize: 14,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    signature(signatureLeft),
                    pw.Column(
                      children: [
                        pw.Container(
                          width: 62,
                          height: 62,
                          alignment: pw.Alignment.center,
                          decoration: pw.BoxDecoration(
                            shape: pw.BoxShape.circle,
                            border: pw.Border.all(width: 2, color: gold),
                          ),
                          child: pw.Container(
                            width: 48,
                            height: 48,
                            alignment: pw.Alignment.center,
                            decoration: pw.BoxDecoration(
                              shape: pw.BoxShape.circle,
                              border: pw.Border.all(width: 0.8, color: gold),
                            ),
                            child: pw.Text(
                              '${issuedOn.year}',
                              style: pw.TextStyle(
                                font: serifBold,
                                fontSize: 12,
                                color: gold,
                              ),
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text(
                          '$date   -   $certificateNo',
                          style: pw.TextStyle(
                            font: serif,
                            fontSize: 9,
                            color: soft,
                          ),
                        ),
                      ],
                    ),
                    signature(signatureRight),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  return pdf.save();
}
