/// Builds registration numbers like `CHO003` for a choir.
class RegistrationNumber {
  RegistrationNumber._();

  /// Three upper-case letters from the choir name, or `CHR` for short names.
  static String prefixFor(String choirName) {
    final letters = choirName.replaceAll(RegExp(r'[^A-Za-z]'), '');
    return letters.length >= 3 ? letters.substring(0, 3).toUpperCase() : 'CHR';
  }

  /// The number after the highest one already used with [prefix].
  ///
  /// Counting members would hand out a number twice once a member is removed,
  /// so this looks at the numbers themselves.
  static String next(String prefix, Iterable<String> existing) {
    var highest = 0;
    final pattern = RegExp('^${RegExp.escape(prefix)}(\\d+)\$');
    for (final number in existing) {
      final match = pattern.firstMatch(number.trim().toUpperCase());
      if (match == null) continue;
      final value = int.parse(match.group(1)!);
      if (value > highest) highest = value;
    }
    return '$prefix${(highest + 1).toString().padLeft(3, '0')}';
  }
}
