import 'package:flutter/material.dart';

import '../utils/treasurer_report_sheet.dart';
import 'contribution_ui.dart';

/// One table of a report, in a card that scrolls sideways on a narrow screen.
class ReportSectionCard extends StatelessWidget {
  const ReportSectionCard({super.key, required this.section});

  final ReportSection section;

  @override
  Widget build(BuildContext context) {
    return SkyCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.title,
            style: const TextStyle(fontWeight: FontWeight.w800, color: Sky.ink),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 40,
              columnSpacing: 22,
              headingTextStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: Sky.ink,
              ),
              columns: [
                for (var i = 0; i < section.headers.length; i++)
                  DataColumn(label: Text(section.headers[i]), numeric: i > 0),
              ],
              rows: [
                for (final row in section.rows)
                  DataRow(
                    cells: [
                      for (final cell in row)
                        DataCell(
                          Text(cell, style: const TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
