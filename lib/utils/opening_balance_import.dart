/// A member a spreadsheet row can be matched to.
class OpeningMember {
  const OpeningMember({
    required this.id,
    required this.name,
    required this.registration,
  });

  final String id;
  final String name;
  final String registration;
}

/// A row that will become an obligation: this member owes this amount.
class OpeningLine {
  const OpeningLine({
    required this.line,
    required this.member,
    required this.amount,
  });

  /// The row number in the file (the first row is 1).
  final int line;
  final OpeningMember member;
  final double amount;
}

/// A row that cannot be used, with the translation key of why.
class OpeningProblem {
  const OpeningProblem({
    required this.line,
    required this.text,
    required this.reason,
  });

  final int line;

  /// What the row said, so the treasurer can find it.
  final String text;
  final String reason;
}

class OpeningImport {
  const OpeningImport({required this.lines, required this.problems});

  final List<OpeningLine> lines;
  final List<OpeningProblem> problems;

  double get total => lines.fold(0, (s, l) => s + l.amount);
  Map<String, double> get amountByMember => {
    for (final l in lines) l.member.id: l.amount,
  };
}

/// An amount as people write it: "12,500", "TZS 12 500", "12500.50". Returns
/// null for anything that is not a positive number.
double? parseOpeningAmount(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  s = s.replaceAll(RegExp(r'[A-Za-z]'), '').replaceAll(RegExp(r'[\s, ]'), '');
  if (s.isEmpty) return null;
  final v = double.tryParse(s);
  if (v == null || v.isNaN || v.isInfinite || v <= 0 || v > 1000000000) {
    return null;
  }
  return v;
}

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Matches the rows of a spreadsheet to the members of a choir.
///
/// A header row is recognised by its words; without one the first column is the
/// member and the second the amount. A member is found by registration number
/// first, then by full name, and a name is used only when exactly one member
/// has it: a guess is never made. A member listed twice, a row with no usable
/// amount, a member who is not found and a currency column that disagrees with
/// [currency] are returned as problems, not imported.
OpeningImport parseOpeningRows(
  List<List<String>> rows,
  List<OpeningMember> members, {
  required String currency,
}) {
  var regCol = -1;
  var nameCol = -1;
  var amountCol = -1;
  var currencyCol = -1;
  var start = 0;

  if (rows.isNotEmpty) {
    final header = [for (final c in rows.first) _norm(c)];
    bool has(String c, List<String> words) => words.any(c.contains);
    for (var i = 0; i < header.length; i++) {
      final c = header[i];
      if (regCol < 0 && has(c, ['reg', 'member id', 'id no', 'namba'])) {
        regCol = i;
      } else if (nameCol < 0 && has(c, ['name', 'member', 'jina'])) {
        nameCol = i;
      } else if (amountCol < 0 &&
          has(c, [
            'amount',
            'owed',
            'balance',
            'deni',
            'kiasi',
            'outstanding',
          ])) {
        amountCol = i;
      } else if (currencyCol < 0 && has(c, ['currency', 'sarafu'])) {
        currencyCol = i;
      }
    }
    if (regCol >= 0 || nameCol >= 0 || amountCol >= 0) {
      start = 1;
    } else {
      regCol = -1;
      nameCol = -1;
      amountCol = -1;
    }
  }
  if (start == 0) {
    nameCol = 0;
    amountCol = 1;
  }
  if (amountCol < 0) {
    // A header with a member column but no amount column: the amount is the
    // column after the last one named.
    amountCol = [regCol, nameCol].reduce((a, b) => a > b ? a : b) + 1;
  }

  final byReg = <String, OpeningMember>{
    for (final m in members)
      if (m.registration.trim().isNotEmpty) _norm(m.registration): m,
  };
  final byName = <String, List<OpeningMember>>{};
  for (final m in members) {
    if (m.name.trim().isEmpty) continue;
    byName.putIfAbsent(_norm(m.name), () => []).add(m);
  }

  final lines = <OpeningLine>[];
  final problems = <OpeningProblem>[];
  final seen = <String>{};

  String cell(List<String> row, int i) =>
      i >= 0 && i < row.length ? row[i].trim() : '';

  for (var r = start; r < rows.length; r++) {
    final row = rows[r];
    final number = r + 1;
    final reg = cell(row, regCol);
    final name = cell(row, nameCol);
    final amountText = cell(row, amountCol);
    final shown = [
      reg,
      name,
      amountText,
    ].where((x) => x.isNotEmpty).join(' · ');
    if (row.every((c) => c.trim().isEmpty)) continue;
    // A row with a member but no amount is a member who owes nothing: skip it
    // quietly, so a template with every member listed can be filled in for
    // just those who owe.
    if (amountText.isEmpty) continue;

    final amount = parseOpeningAmount(amountText);
    if (amount == null) {
      problems.add(
        OpeningProblem(line: number, text: shown, reason: 'obBadAmount'),
      );
      continue;
    }
    final cur = cell(row, currencyCol);
    if (cur.isNotEmpty && cur.toUpperCase() != currency.toUpperCase()) {
      problems.add(
        OpeningProblem(line: number, text: shown, reason: 'obCurrency'),
      );
      continue;
    }

    OpeningMember? found;
    if (reg.isNotEmpty) found = byReg[_norm(reg)];
    if (found == null && name.isNotEmpty) {
      final same = byName[_norm(name)] ?? const [];
      if (same.length > 1) {
        problems.add(
          OpeningProblem(line: number, text: shown, reason: 'obAmbiguous'),
        );
        continue;
      }
      if (same.length == 1) found = same.first;
    }
    // A single column may hold either a registration number or a name.
    if (found == null && regCol < 0 && name.isNotEmpty) {
      found = byReg[_norm(name)];
    }
    if (found == null) {
      problems.add(
        OpeningProblem(line: number, text: shown, reason: 'obUnmatched'),
      );
      continue;
    }
    if (!seen.add(found.id)) {
      problems.add(
        OpeningProblem(line: number, text: shown, reason: 'obDuplicate'),
      );
      continue;
    }
    lines.add(OpeningLine(line: number, member: found, amount: amount));
  }
  return OpeningImport(lines: lines, problems: problems);
}

/// A sheet to fill in: every member with their registration number and an empty
/// amount column.
List<List<String>> openingTemplateRows(List<OpeningMember> members) => [
  ['Registration number', 'Name', 'Amount owed'],
  for (final m in members) [m.registration, m.name, ''],
];
