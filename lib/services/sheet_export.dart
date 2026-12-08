import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../utils/spreadsheet_io.dart';
import '../utils/treasurer_report_sheet.dart';
import 'export_service.dart';
import 'treasurer_report_pdf.dart';

/// Saves tables as a PDF, an Excel file or a CSV file and returns where it
/// went, or null when it could not be saved. [kind] is 'pdf', 'xlsx' or 'csv'.
Future<String?> saveSections({
  required String kind,
  required String fileName,
  required String title,
  required String subtitle,
  required String period,
  required String currency,
  required List<ReportSection> sections,
}) async {
  final export = ExportService();
  if (kind == 'pdf') {
    return export.saveBytes(
      await buildTreasurerReportPdf(
        title: title,
        subtitle: subtitle,
        sections: sections,
        generated: DateFormat('d MMM y HH:mm').format(DateTime.now()),
      ),
      '$fileName.pdf',
    );
  }
  final stacked = stackedSheet(
    title: title,
    period: period,
    currency: currency,
    sections: sections,
  );
  if (kind == 'xlsx') {
    return export.saveBytes(
      encodeXlsx(
        title.length > 28 ? title.substring(0, 28) : title,
        stacked.rows,
      ),
      '$fileName.xlsx',
    );
  }
  String cell(String v) =>
      v.contains(RegExp(r'[",\n]')) ? '"${v.replaceAll('"', '""')}"' : v;
  return export.saveBytes(
    Uint8List.fromList(
      utf8.encode(stacked.rows.map((x) => x.map(cell).join(',')).join('\n')),
    ),
    '$fileName.csv',
  );
}
