import 'choir_codes.dart';

/// Words that are not part of a choir's initials ("Kwaya ya Mtakatifu...").
const _skipWords = {'ya', 'wa', 'la', 'za', 'na', 'of', 'the', 'and', 'de'};

/// An acronym to suggest from a choir's name: the initials of its words,
/// leaving out small linking words. Empty when the name gives fewer than two.
String suggestAcronym(String choirName) {
  final initials = choirName
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((w) => w.isNotEmpty && !_skipWords.contains(w.toLowerCase()))
      .map((w) => w[0])
      .join();
  final acronym = normaliseAcronym(initials);
  return acronym.length >= 2 ? acronym : '';
}

/// Whether a choir name is acceptable for a request: 3 to 50 characters.
bool isValidChoirName(String name) {
  final n = name.trim();
  return n.length >= 3 && n.length <= 50;
}

/// The statuses a request moves through.
const choirRequestStatuses = ['pending', 'approved', 'rejected', 'cancelled'];
