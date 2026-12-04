/// Choir acronyms and the IDs built from them. The database issues the
/// numbers (migration 039); this only checks what is typed and writes IDs the
/// same way the database does, for display and tests.

/// The acronym as it will be stored: capitals and digits only, up to 8.
String normaliseAcronym(String input) {
  final cleaned = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return cleaned.length > 8 ? cleaned.substring(0, 8) : cleaned;
}

/// Whether [acronym], as typed, is acceptable: 2 to 8 letters or digits.
bool isValidAcronym(String acronym) =>
    RegExp(r'^[A-Z0-9]{2,8}$').hasMatch(acronym.trim().toUpperCase());

/// 7 becomes 007, and 12345 stays 12345: padding never cuts a number short.
String padNumber(int n, int width) => n.toString().padLeft(width, '0');

/// A choir's code, such as KTB-001.
String choirCode(String acronym, int choirNumber) =>
    '${acronym.toUpperCase()}-${padNumber(choirNumber, 3)}';

/// A member's ID, such as KTB-001-0001.
String memberIdFor(String acronym, int choirNumber, int memberNumber) =>
    '${choirCode(acronym, choirNumber)}-${padNumber(memberNumber, 4)}';
