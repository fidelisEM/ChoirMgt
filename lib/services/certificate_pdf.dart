import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One person who signs a certificate, with the title in English and Swahili.
class CertificateSignatory {
  const CertificateSignatory(this.english, this.swahili);

  final String english;
  final String swahili;
}

/// The three who sign: the choir's patron, its chairperson and its secretary.
const certificateSignatories = [
  CertificateSignatory('Choir Patron (Spiritual Advisor)', 'Mlezi wa Kwaya'),
  CertificateSignatory('Choir Chairperson', 'Mwenyekiti wa Kwaya'),
  CertificateSignatory('Choir Secretary', 'Katibu wa Kwaya'),
];

/// Draws a certificate on a landscape A4 page: ivory paper, a navy and gold
/// double border, the choir's logo at the top centre, a serif headline with
/// plain details, and three signature lines.
///
/// [logo] is the choir's logo as image bytes; without one a gold seal with
/// the year is drawn instead.
Future<Uint8List> buildCertificatePdf({
  required String holderName,
  required String choirName,
  required String title,
  required String note,
  required String certificateNo,
  required DateTime issuedOn,
  String presentedTo = 'This certificate is proudly presented to',
  Uint8List? logo,
}) async {
  final navy = PdfColor.fromInt(0xFF1B2A5C);
  final gold = PdfColor.fromInt(0xFFB8860B);
  final ink = PdfColor.fromInt(0xFF1F2937);
  final soft = PdfColor.fromInt(0xFF6B7280);
  final paper = PdfColor.fromInt(0xFFFBF7EC);

  final serifBold = pw.Font.timesBold();
  final serifItalic = pw.Font.timesItalic();
  final sans = pw.Font.helvetica();
  final sansBold = pw.Font.helveticaBold();
  final date = issuedOn.toString().split(' ').first;

  pw.Widget seal() => pw.Container(
    width: 64,
    height: 64,
    alignment: pw.Alignment.center,
    decoration: pw.BoxDecoration(
      shape: pw.BoxShape.circle,
      border: pw.Border.all(width: 2, color: gold),
    ),
    child: pw.Container(
      width: 50,
      height: 50,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        border: pw.Border.all(width: 0.8, color: gold),
      ),
      child: pw.Text(
        '${issuedOn.year}',
        style: pw.TextStyle(font: serifBold, fontSize: 13, color: gold),
      ),
    ),
  );

  pw.Widget header() {
    if (logo != null) {
      try {
        return pw.Container(
          width: 64,
          height: 64,
          child: pw.Image(pw.MemoryImage(logo), fit: pw.BoxFit.contain),
        );
      } catch (_) {
        // An image the PDF cannot read: fall back to the seal.
      }
    }
    return seal();
  }

  pw.Widget signature(CertificateSignatory who) => pw.Column(
    children: [
      pw.Container(width: 190, height: 1, color: ink),
      pw.SizedBox(height: 5),
      pw.Text(
        who.english,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: sansBold, fontSize: 9.5, color: navy),
      ),
      pw.Text(
        who.swahili,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: sans, fontSize: 9.5, color: soft),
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
        color: paper,
        padding: const pw.EdgeInsets.all(20),
        child: pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(width: 5, color: navy),
          ),
          padding: const pw.EdgeInsets.all(6),
          child: pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 1.2, color: gold),
            ),
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 40,
              vertical: 20,
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  children: [
                    header(),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      choirName.toUpperCase(),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        font: sansBold,
                        fontSize: 12,
                        color: navy,
                        letterSpacing: 2.5,
                      ),
                    ),
                    pw.SizedBox(height: 8),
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
                        fontSize: 36,
                        color: navy,
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Text(
                      presentedTo,
                      style: pw.TextStyle(
                        font: serifItalic,
                        fontSize: 13,
                        color: soft,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Container(
                      padding: const pw.EdgeInsets.only(
                        left: 30,
                        right: 30,
                        bottom: 3,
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
                          fontSize: 32,
                          color: ink,
                        ),
                      ),
                    ),
                    if (note.isNotEmpty) ...[
                      pw.SizedBox(height: 12),
                      pw.Container(
                        width: 540,
                        child: pw.Text(
                          note,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            font: sans,
                            fontSize: 11.5,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        for (final who in certificateSignatories)
                          signature(who),
                      ],
                    ),
                    pw.SizedBox(height: 10),
                    pw.Text(
                      '$date   -   $certificateNo',
                      style: pw.TextStyle(
                        font: sans,
                        fontSize: 8.5,
                        color: soft,
                      ),
                    ),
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
