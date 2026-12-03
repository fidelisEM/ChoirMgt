/// A long list narrowed by a search, and cut to one page.
class RowSearch<T> {
  const RowSearch({required this.matches, required this.shown});

  /// Every row that fits the search; "select all" means these.
  final List<T> matches;

  /// The first rows of [matches], the ones to draw.
  final List<T> shown;

  /// How many matches are not drawn yet.
  int get remaining => matches.length - shown.length;
}

/// The rows whose [text] contains [query] (ignoring case and spaces at the
/// ends), cut to the first [limit]. A long list drawn whole makes every key
/// press slow.
RowSearch<T> searchRows<T>(
  Iterable<T> rows,
  String query,
  Iterable<String> Function(T row) text, {
  required int limit,
}) {
  final q = query.trim().toLowerCase();
  final matches = [
    for (final r in rows)
      if (q.isEmpty || text(r).any((t) => t.toLowerCase().contains(q))) r,
  ];
  return RowSearch(matches: matches, shown: matches.take(limit).toList());
}
