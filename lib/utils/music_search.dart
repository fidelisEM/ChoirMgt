/// The `or` filter that finds songs whose title, artist or lyrics contain
/// [query] as typed. The value is quoted, so commas and brackets in it do not
/// break the filter.
String musicSearchFilter(String query) {
  // First for LIKE, where % and _ are wildcards, then for the quoted value.
  // PostgREST always reads * as a wildcard, so it stands for any one letter.
  final value = query
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_')
      .replaceAll('*', '_')
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"');
  return [
    for (final column in const ['title', 'artist', 'lyrics'])
      '$column.ilike."%$value%"',
  ].join(',');
}
