/// How many rows are asked for at a time. Supabase returns at most 1,000 rows
/// to any single request (and fewer if the project is set lower), so a long
/// list has to be read a page at a time or it is silently cut short.
const queryPageSize = 500;

/// The most rows [fetchAllRows] will read, as a safety stop.
const queryMaxRows = 200000;

/// Reads every row of a query by asking for it a page at a time.
///
/// [page] runs the query for rows [from] to [to] (both included) and returns
/// them; it must put the rows in a stable order (for example by a unique id),
/// or a row can be skipped or repeated between pages. Reading stops at the
/// first page that comes back with fewer rows than were asked for.
Future<List<Map<String, dynamic>>> fetchAllRows(
  Future<dynamic> Function(int from, int to) page, {
  int pageSize = queryPageSize,
  int maxRows = queryMaxRows,
}) async {
  final out = <Map<String, dynamic>>[];
  for (var from = 0; from < maxRows; from += pageSize) {
    final rows = await page(from, from + pageSize - 1) as List;
    for (final r in rows) {
      out.add(Map<String, dynamic>.from(r as Map));
    }
    if (rows.length < pageSize) break;
  }
  return out;
}
