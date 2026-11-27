import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/receipt_assets.dart';
import '../models/receipt_model.dart';
import '../utils/number_words.dart';
import 'pdf_fonts.dart';

/// The paper a receipt is printed on.
enum ReceiptFormat {
  /// A5 portrait: the usual receipt.
  a5,

  /// A4 portrait, for an office printer.
  a4,

  /// An 80 mm thermal roll.
  thermal,
}

/// The words on a receipt, in the person's language.
class ReceiptLabels {
  const ReceiptLabels({
    required this.title,
    required this.number,
    required this.dateTime,
    required this.paid,
    required this.void_,
    required this.receivedFrom,
    required this.memberId,
    required this.choir,
    required this.phone,
    required this.description,
    required this.amount,
    required this.totalReceived,
    required this.method,
    required this.reference,
    required this.receivedBy,
    required this.inWords,
    required this.notCounted,
    required this.treasurer,
    required this.signature,
    required this.stamp,
    required this.thanks,
    required this.verifyHow,
    required this.scanToVerify,
    required this.computerGenerated,
    required this.reissued,
    required this.countsAs,
    required this.swahili,
    required this.methodName,
  });

  final String title;
  final String number;
  final String dateTime;
  final String paid;
  final String void_;
  final String receivedFrom;
  final String memberId;
  final String choir;
  final String phone;
  final String description;
  final String amount;
  final String totalReceived;
  final String method;
  final String reference;
  final String receivedBy;
  final String inWords;
  final String notCounted;
  final String treasurer;
  final String signature;
  final String stamp;
  final String thanks;
  final String verifyHow;
  final String scanToVerify;
  final String computerGenerated;
  final String reissued;
  final String countsAs;
  final bool swahili;

  /// "Cash", "Mobile money", "Bank transfer" from the stored method name.
  final String Function(String) methodName;
}

String _money(double v, String c) => '$c ${NumberFormat('#,##0.##').format(v)}';

/// The lines of a receipt's table: what this payment counted towards, taken
/// from the real allocations. Nothing is added that was not paid: no standard
/// fees, no default amounts. A part that counted towards nothing is shown as
/// such, and a payment with no allocations at all shows its own description.
List<List<String>> receiptRows(ReceiptData data, ReceiptLabels labels) {
  final rows = <List<String>>[];
  for (final i in data.items) {
    final note =
        i.countedCurrency.isNotEmpty && i.countedCurrency != data.currency
        ? '\n${labels.countsAs} ${_money(i.countedAmount, i.countedCurrency)}'
        : '';
    rows.add(['${i.title}$note', _money(i.amount, data.currency)]);
  }
  if (data.unallocated > 0) {
    rows.add([
      data.items.isEmpty && data.description.isNotEmpty
          ? data.description
          : labels.notCounted,
      _money(data.unallocated, data.currency),
    ]);
  }
  if (rows.isEmpty) {
    rows.add([
      data.description.isNotEmpty ? data.description : labels.title,
      _money(data.amount, data.currency),
    ]);
  }
  return rows;
}

PdfPageFormat _page(ReceiptFormat f) => switch (f) {
  ReceiptFormat.a5 => PdfPageFormat.a5,
  ReceiptFormat.a4 => PdfPageFormat.a4,
  ReceiptFormat.thermal => PdfPageFormat.roll80,
};

/// An official payment receipt: white paper, navy and a little gold, fine
/// borders, the amount received as the most prominent figure, and readable in
/// black and white. Everything on it comes from [data] (the actual payment);
/// the lines are what the payment counted towards, never fees that were not
/// paid.
Future<Uint8List> buildReceiptPdf({
  required ReceiptData data,
  required ReceiptLabels labels,
  Uint8List? logo,
  String? verifyUrl,
  ReceiptFormat format = ReceiptFormat.a5,
  ReceiptAssets? assets,
}) async {
  final fonts = await PdfFonts.load();
  final navy = PdfColor.fromInt(0xFF142B49);
  final gold = PdfColor.fromInt(0xFFC6A04A);
  final muted = PdfColor.fromInt(0xFF4B5B6E);
  final thermal = format == ReceiptFormat.thermal;
  final big = format == ReceiptFormat.a4;

  String money(double v, String c) =>
      '$c ${NumberFormat('#,##0.##').format(v)}';
  final when = data.paidAt == null
      ? ''
      : DateFormat('d MMM y, HH:mm').format(data.paidAt!);
  final inWords = amountLine(
    data.amount,
    data.currency,
    swahili: labels.swahili,
  );

  pw.TextStyle t(double size, {bool bold = false, PdfColor? color}) =>
      pw.TextStyle(
        font: bold ? fonts.bold : fonts.regular,
        fontSize: size * (big ? 1.15 : 1),
        color: color ?? navy,
      );

  pw.Widget kv(String k, String v, {bool boldValue = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: thermal ? 62 : 92,
          child: pw.Text(k, style: t(8.5, color: muted)),
        ),
        pw.Expanded(
          child: pw.Text(v, style: t(9.5, bold: boldValue)),
        ),
      ],
    ),
  );

  // Header: logo or a monogram, the choir, its place and contact, and the QR.
  final initials = data.choirName
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();
  final contact = [
    if (data.contactPhone.isNotEmpty) data.contactPhone,
    if (data.contactEmail.isNotEmpty) data.contactEmail,
  ].join('  ·  ');

  final header = pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      if (!thermal)
        logo != null
            ? pw.Image(
                pw.MemoryImage(logo),
                width: 46,
                height: 46,
                fit: pw.BoxFit.contain,
              )
            : pw.Container(
                width: 46,
                height: 46,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  shape: pw.BoxShape.circle,
                  border: pw.Border.all(color: gold, width: 1.2),
                ),
                child: pw.Text(initials, style: t(15, bold: true)),
              ),
      if (!thermal) pw.SizedBox(width: 10),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: thermal
              ? pw.CrossAxisAlignment.center
              : pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              data.choirName.toUpperCase(),
              style: t(thermal ? 11 : 13, bold: true),
              textAlign: thermal ? pw.TextAlign.center : pw.TextAlign.left,
            ),
            if (data.place.isNotEmpty)
              pw.Text(data.place, style: t(9, color: muted)),
            if (contact.isNotEmpty) pw.Text(contact, style: t(8, color: muted)),
          ],
        ),
      ),
      if (!thermal && verifyUrl != null)
        pw.Column(
          children: [
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              drawText: false,
              data: verifyUrl,
              width: 52,
              height: 52,
              color: navy,
            ),
            pw.SizedBox(height: 2),
            pw.Text(labels.scanToVerify, style: t(6.5, color: muted)),
          ],
        ),
    ],
  );

  final rows = receiptRows(data, labels);

  final table = pw.Table(
    border: pw.TableBorder.all(color: navy, width: 0.5),
    columnWidths: {
      0: const pw.FlexColumnWidth(3),
      1: const pw.FlexColumnWidth(1.4),
    },
    children: [
      pw.TableRow(
        decoration: pw.BoxDecoration(color: navy),
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.all(5),
            child: pw.Text(
              labels.description,
              style: t(9, bold: true, color: PdfColors.white),
            ),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.all(5),
            child: pw.Text(
              labels.amount,
              style: t(9, bold: true, color: PdfColors.white),
              textAlign: pw.TextAlign.right,
            ),
          ),
        ],
      ),
      for (final r in rows)
        pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(r[0], style: t(9.5)),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(
                r[1],
                style: t(9.5),
                textAlign: pw.TextAlign.right,
              ),
            ),
          ],
        ),
    ],
  );

  // The amount received: the largest figure on the page, in a bordered box so
  // it stands out in black and white too.
  final total = pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: navy, width: 1.4),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(labels.totalReceived, style: t(9.5, bold: true)),
        pw.Text(
          money(data.amount, data.currency),
          style: t(thermal ? 15 : 20, bold: true),
        ),
      ],
    ),
  );

  final signImage = assets?.signature == null
      ? null
      : pw.MemoryImage(assets!.signature!);
  final stampImage = assets?.stamp == null
      ? null
      : pw.MemoryImage(assets!.stamp!);

  // The signer's own name and title are printed when the choir set them up;
  // otherwise the name of whoever received the money, as before.
  pw.Widget signature(String label, String name) => pw.Expanded(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (signImage != null)
          pw.Container(
            height: thermal ? 22 : 30,
            alignment: pw.Alignment.bottomLeft,
            child: pw.Image(
              signImage,
              height: thermal ? 22 : 30,
              fit: pw.BoxFit.contain,
            ),
          )
        else
          pw.SizedBox(height: thermal ? 22 : 30),
        pw.Container(height: 0.6, color: navy),
        pw.SizedBox(height: 2),
        pw.Text(
          (assets?.signerTitle ?? '').isNotEmpty ? assets!.signerTitle : label,
          style: t(8, color: muted),
        ),
        if ((assets?.signerName ?? '').isNotEmpty)
          pw.Text(assets!.signerName, style: t(9, bold: true))
        else if (name.isNotEmpty)
          pw.Text(name, style: t(9, bold: true)),
      ],
    ),
  );

  final content = pw.Container(
    decoration: thermal
        ? null
        : pw.BoxDecoration(border: pw.Border.all(color: navy, width: 0.8)),
    padding: pw.EdgeInsets.all(thermal ? 4 : 16),
    child: pw.Stack(
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            header,
            pw.SizedBox(height: 6),
            pw.Container(height: 1.4, color: gold),
            pw.SizedBox(height: 1.5),
            pw.Container(height: 0.4, color: navy),
            pw.SizedBox(height: 8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    labels.title,
                    style: pw.TextStyle(
                      font: fonts.bold,
                      fontSize: (thermal ? 11 : 14) * (big ? 1.15 : 1),
                      color: navy,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: navy, width: 1.2),
                  ),
                  child: pw.Text(
                    data.voided ? labels.void_ : labels.paid,
                    style: t(10, bold: true),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            kv(labels.number, data.receiptNo, boldValue: true),
            kv(labels.dateTime, when),
            pw.SizedBox(height: 8),
            pw.Text(
              labels.receivedFrom.toUpperCase(),
              style: t(8, bold: true, color: gold),
            ),
            pw.Container(height: 0.4, color: navy),
            pw.SizedBox(height: 3),
            pw.Text(data.payerName, style: t(11.5, bold: true)),
            if (data.payerId.isNotEmpty) kv(labels.memberId, data.payerId),
            if (!data.isChoir) kv(labels.choir, data.choirName),
            if (data.payerPhone.isNotEmpty) kv(labels.phone, data.payerPhone),
            pw.SizedBox(height: 8),
            table,
            pw.SizedBox(height: 6),
            total,
            pw.SizedBox(height: 6),
            kv(labels.method, labels.methodName(data.method)),
            if (data.reference.isNotEmpty) kv(labels.reference, data.reference),
            if (data.receivedBy.isNotEmpty)
              kv(labels.receivedBy, data.receivedBy),
            if (inWords != null) kv(labels.inWords, inWords),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                signature(labels.treasurer, data.receivedBy),
                pw.SizedBox(width: 14),
                if (!thermal && stampImage != null)
                  pw.Container(
                    width: 74,
                    height: 54,
                    alignment: pw.Alignment.center,
                    child: pw.Image(stampImage, fit: pw.BoxFit.contain),
                  )
                else if (!thermal)
                  pw.Container(
                    width: 74,
                    height: 54,
                    alignment: pw.Alignment.center,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: navy, width: 0.6),
                    ),
                    child: pw.Text(labels.stamp, style: t(7.5, color: muted)),
                  ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              labels.thanks,
              style: pw.TextStyle(
                font: fonts.regular,
                fontSize: 9 * (big ? 1.15 : 1),
                color: navy,
                fontStyle: pw.FontStyle.italic,
              ),
              textAlign: pw.TextAlign.center,
            ),
            pw.SizedBox(height: 6),
            pw.Container(height: 0.4, color: navy),
            pw.SizedBox(height: 3),
            if (verifyUrl != null)
              pw.Text(
                '${labels.verifyHow}\n$verifyUrl',
                style: t(7, color: muted),
                textAlign: pw.TextAlign.center,
              ),
            if (thermal && verifyUrl != null) ...[
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  drawText: false,
                  data: verifyUrl,
                  width: 70,
                  height: 70,
                  color: navy,
                ),
              ),
            ],
            pw.SizedBox(height: 3),
            pw.Text(
              [
                labels.computerGenerated,
                if (data.reissueCount > 0)
                  '${labels.reissued} ${data.reissueCount}',
              ].join('  ·  '),
              style: t(7, color: muted),
              textAlign: pw.TextAlign.center,
            ),
            if (data.voided && data.voidReason.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 3),
                child: pw.Text(
                  data.voidReason,
                  style: t(8, bold: true),
                  textAlign: pw.TextAlign.center,
                ),
              ),
          ],
        ),
        // A void receipt is struck through so it cannot be used by mistake,
        // in colour and in black and white.
        if (data.voided)
          pw.Positioned.fill(
            child: pw.Center(
              child: pw.Transform.rotateBox(
                angle: 0.5,
                child: pw.Text(
                  labels.void_,
                  style: pw.TextStyle(
                    font: fonts.bold,
                    fontSize: 64,
                    color: PdfColors.grey400,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  final pdf = pw.Document(
    title: '${labels.title} ${data.receiptNo}',
    theme: fonts.theme,
  );
  if (thermal) {
    pdf.addPage(
      pw.Page(
        pageFormat: _page(format).copyWith(
          marginLeft: 6,
          marginRight: 6,
          marginTop: 8,
          marginBottom: 8,
        ),
        build: (_) => content,
      ),
    );
  } else {
    pdf.addPage(
      pw.MultiPage(
        pageFormat: _page(format),
        margin: pw.EdgeInsets.all(big ? 36 : 22),
        build: (_) => [content],
      ),
    );
  }
  return pdf.save();
}
