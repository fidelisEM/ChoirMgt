import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_fonts.dart';

import '../utils/certificate_signatories.dart';

/// The offices that sign, in the order they appear: patron, chairperson,
/// secretary. Each has a title in English and in Swahili.
class CertificateSignatory {
  const CertificateSignatory(this.english, this.swahili);

  final String english;
  final String swahili;
}

const certificateSignatories = [
  CertificateSignatory('CHOIR PATRON', 'Mlezi wa Kwaya'),
  CertificateSignatory('CHOIR CHAIRPERSON', 'Mwenyekiti wa Kwaya'),
  CertificateSignatory('CHOIR SECRETARY', 'Katibu wa Kwaya'),
];

// A4 landscape, in points.
const _pageWidth = 841.89;
const _pageHeight = 595.28;

/// Draws a certificate: ivory paper with faint staff lines and a watermark
/// cross, a double gold border with flourished corners, the choir's logo and
/// name, the title, the recipient, three signature sections and a QR code
/// that opens the online verification page.
///
/// Everything but the logo is vector, so it stays sharp at any print size.
/// [logo] is the choir's logo as image bytes; without one a gold seal with
/// the year is drawn. [verifyUrl] is what the QR code opens; without it no
/// QR code is drawn.
Future<Uint8List> buildCertificatePdf({
  required String holderName,
  required String choirName,
  required String title,
  required String note,
  required String certificateNo,
  required DateTime issuedOn,
  String presentedTo = 'This certificate is proudly presented to',
  Uint8List? logo,
  String? verifyUrl,
  SignatoryNames signatories = const SignatoryNames(),
  String issuedLabel = 'Date of issue',
  String numberLabel = 'Certificate No.',
  String verifyCaption = 'Scan to verify',
  String memberId = '',
  String memberIdLabel = 'Member ID',
}) async {
  final gold = PdfColor.fromInt(0xFFC6A04A);
  final navy = PdfColor.fromInt(0xFF142B49);
  final ivory = PdfColor.fromInt(0xFFFFFDF5);
  final champagne = PdfColor.fromInt(0xFFE6D5A3);
  final muted = PdfColor.fromInt(0xFF5B6B7F);
  final watermark = PdfColor.fromInt(0xFFF8F4E8);

  final serif = pw.Font.times();
  final serifBold = pw.Font.timesBold();
  final serifItalic = pw.Font.timesItalic();
  final fonts = await PdfFonts.load();
  final sans = fonts.regular;
  final sansBold = fonts.bold;

  final date = issuedOn.toString().split(' ').first;
  final choir = splitChoirName(choirName);

  // ------------------------------------------------------------ ornaments
  pw.Widget cross(double h, PdfColor color) {
    final w = h * 0.62;
    final t = h * 0.1;
    return pw.SizedBox(
      width: w,
      height: h,
      child: pw.Stack(
        children: [
          pw.Positioned(
            left: (w - t) / 2,
            top: 0,
            child: pw.Container(width: t, height: h, color: color),
          ),
          pw.Positioned(
            left: 0,
            top: h * 0.28,
            child: pw.Container(width: w, height: t, color: color),
          ),
        ],
      ),
    );
  }

  pw.Widget musicNote() => pw.SizedBox(
    width: 20,
    height: 32,
    child: pw.Stack(
      children: [
        pw.Positioned(
          left: 0,
          bottom: 0,
          child: pw.Transform.rotate(
            angle: 0.35,
            child: pw.Container(
              width: 12,
              height: 8.5,
              decoration: pw.BoxDecoration(
                color: gold,
                borderRadius: pw.BorderRadius.circular(4.5),
              ),
            ),
          ),
        ),
        pw.Positioned(
          left: 10.4,
          bottom: 4,
          child: pw.Container(width: 1.5, height: 26, color: gold),
        ),
        pw.Positioned(
          left: 11,
          top: 0,
          child: pw.Transform.rotate(
            angle: -0.6,
            child: pw.Container(width: 9, height: 1.8, color: gold),
          ),
        ),
      ],
    ),
  );

  pw.Widget diamond() => pw.Transform.rotate(
    angle: 0.785398,
    child: pw.Container(width: 6, height: 6, color: gold),
  );

  /// A fine gold line with a small diamond or cross in the middle.
  pw.Widget ornamentLine({double side = 90, bool withCross = false}) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(width: side, height: 0.9, color: gold),
      pw.SizedBox(width: 8),
      withCross ? cross(15, gold) : diamond(),
      pw.SizedBox(width: 8),
      pw.Container(width: side, height: 0.9, color: gold),
    ],
  );

  pw.Widget staff(double width) => pw.Container(
    width: width,
    child: pw.Column(
      children: [
        for (var i = 0; i < 5; i++)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 7),
            height: 0.8,
            color: champagne,
          ),
      ],
    ),
  );

  pw.Widget seal() => pw.Container(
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
        style: pw.TextStyle(font: serifBold, fontSize: 13, color: gold),
      ),
    ),
  );

  pw.Widget logoOrSeal() {
    if (logo != null) {
      try {
        return pw.Container(
          width: 62,
          height: 62,
          child: pw.Image(pw.MemoryImage(logo), fit: pw.BoxFit.contain),
        );
      } catch (_) {
        // An image the PDF cannot read: fall back to the seal.
      }
    }
    return seal();
  }

  void paintWatermark(PdfGraphics g, PdfPoint size) {
    const h = 340.0;
    const w = h * 0.62;
    const t = h * 0.1;
    final cx = size.x / 2;
    final top = size.y / 2 + h / 2;
    final bottom = size.y / 2 - h / 2;
    final barBottom = top - h * 0.28 - t;
    g
      ..setFillColor(watermark)
      ..moveTo(cx - t / 2, top)
      ..lineTo(cx + t / 2, top)
      ..lineTo(cx + t / 2, barBottom + t)
      ..lineTo(cx + w / 2, barBottom + t)
      ..lineTo(cx + w / 2, barBottom)
      ..lineTo(cx + t / 2, barBottom)
      ..lineTo(cx + t / 2, bottom)
      ..lineTo(cx - t / 2, bottom)
      ..lineTo(cx - t / 2, barBottom)
      ..lineTo(cx - w / 2, barBottom)
      ..lineTo(cx - w / 2, barBottom + t)
      ..lineTo(cx - t / 2, barBottom + t)
      ..closePath()
      ..fillPath();
  }

  /// Gold flourishes at the four corners, inside the border.
  void paintCorners(PdfGraphics g, PdfPoint size) {
    g
      ..setStrokeColor(gold)
      ..setFillColor(gold)
      ..setLineWidth(1.1);
    const inset = 38.0;
    for (final sx in const [1.0, -1.0]) {
      for (final sy in const [1.0, -1.0]) {
        final x = sx > 0 ? inset : size.x - inset;
        final y = sy > 0 ? inset : size.y - inset;
        g
          ..moveTo(x, y + sy * 56)
          ..curveTo(x, y + sy * 20, x + sx * 20, y, x + sx * 56, y)
          ..strokePath()
          ..setLineWidth(0.7)
          ..moveTo(x + sx * 9, y + sy * 36)
          ..curveTo(
            x + sx * 9,
            y + sy * 17,
            x + sx * 17,
            y + sy * 9,
            x + sx * 36,
            y + sy * 9,
          )
          ..strokePath()
          ..setLineWidth(1.1)
          ..drawEllipse(x + sx * 15, y + sy * 15, 2.6, 2.6)
          ..fillPath();
      }
    }
  }

  // ----------------------------------------------------------- signatures
  pw.Widget signature(CertificateSignatory who, String name) => pw.SizedBox(
    width: 215,
    child: pw.Column(
      children: [
        pw.SizedBox(height: 26),
        pw.Container(height: 1, color: navy),
        pw.SizedBox(height: 5),
        pw.Text(
          name,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(font: serifBold, fontSize: 12.5, color: navy),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          who.english,
          style: pw.TextStyle(
            font: sansBold,
            fontSize: 8.5,
            color: gold,
            letterSpacing: 1.2,
          ),
        ),
        pw.Text(
          who.swahili,
          style: pw.TextStyle(font: sans, fontSize: 8, color: muted),
        ),
      ],
    ),
  );

  final names = [
    signatories.patron,
    signatories.chairperson,
    signatories.secretary,
  ];

  // ----------------------------------------------------------------- page
  final pdf = pw.Document(title: title, author: choirName, theme: fonts.theme);
  pdf.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(_pageWidth, _pageHeight),
      margin: pw.EdgeInsets.zero,
      build: (context) => pw.Stack(
        children: [
          // Warm-white paper.
          pw.Positioned.fill(child: pw.Container(color: ivory)),

          // Faint staff lines behind the title and above the signatures.
          pw.Positioned(
            left: 70,
            right: 70,
            top: 178,
            child: pw.Opacity(opacity: 0.55, child: staff(700)),
          ),
          pw.Positioned(
            left: 70,
            right: 70,
            bottom: 138,
            child: pw.Opacity(opacity: 0.55, child: staff(700)),
          ),

          // A very faint cross behind the text, drawn as one shape so the two
          // bars do not darken where they meet.
          pw.Positioned.fill(
            child: pw.CustomPaint(
              size: const PdfPoint(_pageWidth, _pageHeight),
              painter: paintWatermark,
            ),
          ),

          // Double gold border.
          pw.Positioned.fill(
            child: pw.Padding(
              padding: const pw.EdgeInsets.all(22),
              child: pw.Container(
                padding: const pw.EdgeInsets.all(5),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(width: 3, color: gold),
                ),
                child: pw.Container(
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(width: 0.8, color: gold),
                  ),
                ),
              ),
            ),
          ),

          // Corner flourishes.
          pw.Positioned.fill(
            child: pw.CustomPaint(
              size: const PdfPoint(_pageWidth, _pageHeight),
              painter: paintCorners,
            ),
          ),

          // The certificate.
          pw.Positioned.fill(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 58,
                vertical: 44,
              ),
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  // Header: logo, notes, choir name, place.
                  pw.Column(
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.center,
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          musicNote(),
                          pw.SizedBox(width: 38),
                          logoOrSeal(),
                          pw.SizedBox(width: 38),
                          musicNote(),
                        ],
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        choir.name.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          font: serifBold,
                          fontSize: 17,
                          color: navy,
                          letterSpacing: 2.4,
                        ),
                      ),
                      if (choir.place.isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 3),
                          child: pw.Text(
                            choir.place.toUpperCase(),
                            style: pw.TextStyle(
                              font: serif,
                              fontSize: 11,
                              color: gold,
                              letterSpacing: 5,
                            ),
                          ),
                        ),
                      pw.SizedBox(height: 8),
                      ornamentLine(withCross: true),
                    ],
                  ),

                  // Title, recipient and message.
                  pw.Column(
                    children: [
                      pw.Text(
                        title.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          font: serifBold,
                          fontSize: 32,
                          color: gold,
                          letterSpacing: 3,
                        ),
                      ),
                      pw.SizedBox(height: 10),
                      pw.Text(
                        presentedTo,
                        style: pw.TextStyle(
                          font: serifItalic,
                          fontSize: 13,
                          color: muted,
                        ),
                      ),
                      pw.SizedBox(height: 8),
                      ornamentLine(side: 60),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        holderName,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          font: serifBold,
                          fontSize: 36,
                          color: navy,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      ornamentLine(side: 60),
                      if (memberId.isNotEmpty) ...[
                        pw.SizedBox(height: 6),
                        pw.Text(
                          '$memberIdLabel: $memberId',
                          style: pw.TextStyle(
                            font: serifBold,
                            fontSize: 12,
                            color: gold,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                      if (note.isNotEmpty) ...[
                        pw.SizedBox(height: 10),
                        pw.Container(
                          width: 540,
                          child: pw.Text(
                            note,
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                              font: serifItalic,
                              fontSize: 13,
                              color: navy,
                              lineSpacing: 3,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Signatures, then the verification strip.
                  pw.Column(
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < 3; i++)
                            signature(certificateSignatories[i], names[i]),
                        ],
                      ),
                      pw.SizedBox(height: 12),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 52),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: pw.CrossAxisAlignment.end,
                          children: [
                            pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  issuedLabel.toUpperCase(),
                                  style: pw.TextStyle(
                                    font: sansBold,
                                    fontSize: 7,
                                    color: gold,
                                    letterSpacing: 1,
                                  ),
                                ),
                                pw.Text(
                                  date,
                                  style: pw.TextStyle(
                                    font: sans,
                                    fontSize: 10,
                                    color: navy,
                                  ),
                                ),
                              ],
                            ),
                            pw.Column(
                              children: [
                                pw.Text(
                                  numberLabel.toUpperCase(),
                                  style: pw.TextStyle(
                                    font: sansBold,
                                    fontSize: 7,
                                    color: gold,
                                    letterSpacing: 1,
                                  ),
                                ),
                                pw.Text(
                                  certificateNo,
                                  style: pw.TextStyle(
                                    font: sansBold,
                                    fontSize: 10,
                                    color: navy,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            if (verifyUrl != null)
                              pw.Column(
                                children: [
                                  pw.BarcodeWidget(
                                    barcode: pw.Barcode.qrCode(),
                                    data: verifyUrl,
                                    width: 46,
                                    height: 46,
                                    color: navy,
                                  ),
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    verifyCaption,
                                    style: pw.TextStyle(
                                      font: sans,
                                      fontSize: 6.5,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              )
                            else
                              pw.SizedBox(width: 46),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  return pdf.save();
}
