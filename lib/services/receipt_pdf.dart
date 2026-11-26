import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../utils/allocation_rules.dart';
import 'pdf_fonts.dart';

/// The words on a receipt, in the person's language.
class ReceiptLabels {
  const ReceiptLabels({
    required this.title,
    required this.number,
    required this.date,
    required this.receivedFrom,
    required this.choir,
    required this.amount,
    required this.method,
    required this.reference,
    required this.description,
    required this.receivedBy,
    required this.countedTowards,
    required this.notCounted,
    required this.reversed,
    required this.thanks,
  });

  final String title;
  final String number;
  final String date;
  final String receivedFrom;
  final String choir;
  final String amount;
  final String method;
  final String reference;
  final String description;
  final String receivedBy;
  final String countedTowards;
  final String notCounted;
  final String reversed;
  final String thanks;
}

/// One line saying how much of the payment counted towards a contribution.
class ReceiptCount {
  const ReceiptCount({
    required this.contribution,
    required this.amount,
    required this.currency,
  });

  final String contribution;
  final double amount;
  final String currency;
}

/// A receipt for one payment, from a member or from a choir. It says who paid,
/// how much and how, which contributions it counted towards, and any part that
/// was kept unallocated. A reversed payment is marked as reversed.
Future<Uint8List> buildReceiptPdf({
  required ReceiptLabels labels,
  required String paymentId,
  required DateTime date,
  required String payer,
  required String choirName,
  required double amount,
  required String currency,
  required String method,
  required String reference,
  required String description,
  required String receivedBy,
  required List<ReceiptCount> counts,
  required double unallocated,
  required bool reversed,
  String reversalReason = '',
}) async {
  final fonts = await PdfFonts.load();
  final pdf = pw.Document(title: labels.title, theme: fonts.theme);
  String money(double v, String c) =>
      '$c ${NumberFormat('#,##0.##').format(v)}';
  pw.Widget row(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 130,
          child: pw.Text(
            label,
            style: pw.TextStyle(font: fonts.bold, fontSize: 11),
          ),
        ),
        pw.Expanded(
          child: pw.Text(value, style: const pw.TextStyle(fontSize: 11)),
        ),
      ],
    ),
  );

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            labels.title,
            style: pw.TextStyle(font: fonts.bold, fontSize: 20),
          ),
          pw.SizedBox(height: 4),
          pw.Text(choirName, style: const pw.TextStyle(fontSize: 12)),
          pw.Divider(),
          if (reversed)
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.all(6),
              color: PdfColors.red100,
              child: pw.Text(
                '${labels.reversed}${reversalReason.isEmpty ? '' : ': $reversalReason'}',
                style: pw.TextStyle(font: fonts.bold, fontSize: 11),
              ),
            ),
          row(labels.number, receiptNumber(paymentId, date)),
          row(labels.date, DateFormat('d MMM y').format(date)),
          row(labels.receivedFrom, payer),
          row(labels.choir, choirName),
          row(labels.amount, money(amount, currency)),
          if (method.isNotEmpty) row(labels.method, method),
          if (reference.isNotEmpty) row(labels.reference, reference),
          if (description.isNotEmpty) row(labels.description, description),
          row(labels.receivedBy, receivedBy),
          if (counts.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text(
              labels.countedTowards,
              style: pw.TextStyle(font: fonts.bold, fontSize: 11),
            ),
            for (final c in counts)
              pw.Text(
                '${c.contribution}: ${money(c.amount, c.currency)}',
                style: const pw.TextStyle(fontSize: 11),
              ),
          ],
          if (unallocated > 0) ...[
            pw.SizedBox(height: 6),
            pw.Text(
              '${labels.notCounted}: ${money(unallocated, currency)}',
              style: const pw.TextStyle(fontSize: 11),
            ),
          ],
          pw.Spacer(),
          pw.Text(labels.thanks, style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    ),
  );
  return pdf.save();
}
