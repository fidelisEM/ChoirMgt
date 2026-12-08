/// Finds place names that are probably the same place written differently
/// ("Tanzania" and "United Republic of Tanzania", "St Mary" and "St. Mary"),
/// so an admin can pick one spelling for all of them. Choirs only count as the
/// same parish, jimbo or taifa when the names match, so inconsistent
/// spellings leave choirs out of their unit.

/// Lowercase letters and digits only: "St. Mary" and "st  mary" and "stmary"
/// are the same.
String compactPlace(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

Set<String> _words(String s) => s
    .toLowerCase()
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((w) => w.isNotEmpty)
    .toSet();

/// A group of spellings that look like one place.
class LocationCluster {
  LocationCluster(this.counts);

  /// Each spelling and how many choirs use it.
  final Map<String, int> counts;

  List<String> get variants => counts.keys.toList();

  int get total => counts.values.fold(0, (a, b) => a + b);

  /// The spelling most choirs already use; the longest on a tie.
  String get suggested {
    final entries = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : b.key.length.compareTo(a.key.length);
      });
    return entries.first.key;
  }
}

/// Groups the spellings in [values] that look alike and returns only the
/// groups with more than one spelling.
///
/// Spellings are alike when they differ only in capitals, spaces or
/// punctuation. With [allowContainment] one is also alike another when all its
/// words appear in the other ("Tanzania" and "United Republic of Tanzania");
/// that is right for countries and dioceses but not for parishes, where
/// "Mary" and "St Mary" can be different parishes.
List<LocationCluster> clusterLocations(
  Iterable<String> values, {
  bool allowContainment = false,
}) {
  final counts = <String, int>{};
  for (final raw in values) {
    final v = raw.trim();
    if (v.isEmpty) continue;
    counts[v] = (counts[v] ?? 0) + 1;
  }
  final names = counts.keys.toList();
  final parent = List<int>.generate(names.length, (i) => i);
  int find(int i) => parent[i] == i ? i : parent[i] = find(parent[i]);
  void join(int a, int b) => parent[find(a)] = find(b);

  final words = [for (final n in names) _words(n)];
  for (var i = 0; i < names.length; i++) {
    for (var j = i + 1; j < names.length; j++) {
      final same = compactPlace(names[i]) == compactPlace(names[j]);
      final contained =
          allowContainment &&
          words[i].isNotEmpty &&
          words[j].isNotEmpty &&
          (words[i].containsAll(words[j]) || words[j].containsAll(words[i]));
      if (same || contained) join(i, j);
    }
  }

  final groups = <int, Map<String, int>>{};
  for (var i = 0; i < names.length; i++) {
    groups.putIfAbsent(find(i), () => {})[names[i]] = counts[names[i]]!;
  }
  return [
    for (final g in groups.values)
      if (g.length > 1) LocationCluster(g),
  ];
}
