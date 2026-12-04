import 'opening_balance_import.dart' show parseOpeningAmount;

/// One money-in line of a mobile money or bank statement.
class StatementLine {
  const StatementLine({
    required this.row,
    required this.date,
    required this.reference,
    required this.details,
    required this.amount,
    required this.currency,
  });

  /// The row number in the file (the first row is 1).
  final int row;
  final DateTime? date;
  final String reference;
  final String details;
  final double amount;

  /// Empty when the statement does not say.
  final String currency;
}

/// What was read from a statement file.
class StatementParse {
  const StatementParse({
    required this.lines,
    required this.skipped,
    required this.readable,
  });

  /// Money in only.
  final List<StatementLine> lines;

  /// Rows that were money out, failed, reversed or empty.
  final int skipped;

  /// False when no column that looks like a reference and an amount was found.
  final bool readable;
}

String _w(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

DateTime? _date(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final iso = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})').firstMatch(s);
  if (iso != null) {
    return DateTime(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  }
  final dmy = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})').firstMatch(s);
  if (dmy != null) {
    return DateTime(
      int.parse(dmy.group(3)!),
      int.parse(dmy.group(2)!),
      int.parse(dmy.group(1)!),
    );
  }
  const months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };
  final named = RegExp(
    r'^(\d{1,2})[- ]([A-Za-z]{3})[a-z]*[- ,]+(\d{4})',
  ).firstMatch(s);
  if (named != null) {
    final m = months[named.group(2)!.toLowerCase()];
    if (m != null) {
      return DateTime(
        int.parse(named.group(3)!),
        m,
        int.parse(named.group(1)!),
      );
    }
  }
  return null;
}

/// Reads the money-in lines of a statement. A header row is looked for in the
/// first 15 rows (statements often start with the account's details); columns
/// are recognised by their words: a reference or receipt number, a date, the
/// details, and either separate "paid in" and "withdrawn" columns or a single
/// amount column where money out is negative. Failed, reversed and cancelled
/// rows are skipped. Nothing is guessed: a statement without recognisable
/// columns is reported as not readable.
StatementParse parseStatement(List<List<String>> rows) {
  var headerAt = -1;
  var best = 0;
  final words = [
    'receipt',
    'reference',
    'ref',
    'date',
    'time',
    'details',
    'description',
    'narration',
    'paid in',
    'credit',
    'amount',
    'withdrawn',
    'debit',
    'status',
    'balance',
    'transaction',
  ];
  for (var i = 0; i < rows.length && i < 15; i++) {
    final cells = [for (final c in rows[i]) _w(c)];
    final hits = words.where((w) => cells.any((c) => c.contains(w))).length;
    if (hits > best) {
      best = hits;
      headerAt = i;
    }
  }
  if (headerAt < 0 || best < 2) {
    return const StatementParse(lines: [], skipped: 0, readable: false);
  }

  final header = [for (final c in rows[headerAt]) _w(c)];
  int find(List<String> any, {List<String> not = const []}) {
    for (var i = 0; i < header.length; i++) {
      final h = header[i];
      if (h.isEmpty) continue;
      if (not.any(h.contains)) continue;
      if (any.any(h.contains)) return i;
    }
    return -1;
  }

  final refCol = find([
    'receipt no',
    'receipt',
    'reference',
    'ref',
    'transaction id',
    'txn',
    'trans id',
  ]);
  final dateCol = find(['completion time', 'date', 'time']);
  final detailsCol = find([
    'details',
    'description',
    'narration',
    'particulars',
    'remark',
  ]);
  final inCol = find(['paid in', 'credit', 'money in', 'deposit', 'received']);
  final outCol = find(['withdrawn', 'debit', 'money out', 'paid out']);
  final amountCol = find(['amount'], not: ['balance']);
  final statusCol = find(['status']);
  final currencyCol = find(['currency']);

  if ((inCol < 0 && amountCol < 0) || (refCol < 0 && detailsCol < 0)) {
    return const StatementParse(lines: [], skipped: 0, readable: false);
  }

  String cell(List<String> r, int i) =>
      i >= 0 && i < r.length ? r[i].trim() : '';

  final lines = <StatementLine>[];
  var skipped = 0;
  for (var r = headerAt + 1; r < rows.length; r++) {
    final row = rows[r];
    if (row.every((c) => c.trim().isEmpty)) continue;

    final status = _w(cell(row, statusCol));
    if (status.contains('fail') ||
        status.contains('revers') ||
        status.contains('cancel')) {
      skipped++;
      continue;
    }

    double? amount;
    if (inCol >= 0) {
      amount = parseOpeningAmount(cell(row, inCol));
    } else {
      final raw = cell(row, amountCol);
      if (!raw.trim().startsWith('-') && !raw.trim().startsWith('(')) {
        amount = parseOpeningAmount(raw);
      }
    }
    if (amount == null) {
      skipped++;
      continue;
    }
    // A row that also shows money out is not a payment in.
    if (outCol >= 0 &&
        parseOpeningAmount(cell(row, outCol)) != null &&
        inCol >= 0 &&
        parseOpeningAmount(cell(row, inCol)) == null) {
      skipped++;
      continue;
    }

    lines.add(
      StatementLine(
        row: r + 1,
        date: _date(cell(row, dateCol)),
        reference: cell(row, refCol),
        details: cell(row, detailsCol),
        amount: amount,
        currency: cell(row, currencyCol).toUpperCase(),
      ),
    );
  }
  return StatementParse(lines: lines, skipped: skipped, readable: true);
}

/// A payment report waiting for the treasurer, as far as matching needs it.
class ClaimRef {
  const ClaimRef({
    required this.id,
    required this.name,
    required this.reference,
    required this.amount,
    required this.currency,
    required this.paidOn,
  });

  final String id;
  final String name;
  final String reference;
  final double amount;
  final String currency;
  final DateTime paidOn;
}

enum MatchQuality {
  /// Same reference, same amount, same currency and a date within a week:
  /// safe to confirm in one tap.
  agrees,

  /// Same reference but the amount is not the same: look at it yourself.
  amountDiffers,

  /// Same reference but the statement is in another currency.
  currencyDiffers,

  /// Same reference and amount, but the dates are more than a week apart.
  dateFar,
}

class StatementMatch {
  const StatementMatch({
    required this.claim,
    required this.line,
    required this.quality,
  });

  final ClaimRef claim;
  final StatementLine line;
  final MatchQuality quality;

  bool get safe => quality == MatchQuality.agrees;
}

class MatchResult {
  const MatchResult({
    required this.matches,
    required this.ambiguous,
    required this.claimsWithoutLine,
    required this.linesWithoutClaim,
  });

  final List<StatementMatch> matches;

  /// Claims whose reference fits more than one line, or lines that fit more
  /// than one claim: never matched automatically.
  final List<ClaimRef> ambiguous;
  final List<ClaimRef> claimsWithoutLine;
  final List<StatementLine> linesWithoutClaim;

  List<StatementMatch> get safeMatches => [
    for (final m in matches)
      if (m.safe) m,
  ];
}

/// A reference with only letters and digits, lower case, so "QK12 AB-9" and
/// "qk12ab9" are the same.
String normalizeReference(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

bool _fits(ClaimRef c, StatementLine l) {
  final ref = normalizeReference(c.reference);
  if (ref.isEmpty) return false;
  if (normalizeReference(l.reference) == ref) return true;
  // A short reference could appear inside any text; only long ones are looked
  // for in the details.
  return ref.length >= 6 && normalizeReference(l.details).contains(ref);
}

/// Pairs the waiting payment reports with the money-in lines of a statement by
/// reference. A pair is "safe" only when the amount, the currency (when the
/// statement gives one) and the date also agree. A claim that fits two lines,
/// or a line that fits two claims, is left for the treasurer and never paired.
MatchResult matchStatement(
  List<StatementLine> lines,
  List<ClaimRef> claims, {
  String defaultCurrency = 'TZS',
}) {
  final fitsOf = <String, List<StatementLine>>{
    for (final c in claims)
      c.id: [
        for (final l in lines)
          if (_fits(c, l)) l,
      ],
  };
  final claimsOf = <int, List<ClaimRef>>{
    for (final l in lines)
      l.row: [
        for (final c in claims)
          if (_fits(c, l)) c,
      ],
  };

  final matches = <StatementMatch>[];
  final ambiguous = <ClaimRef>[];
  final withoutLine = <ClaimRef>[];
  final usedRows = <int>{};

  for (final c in claims) {
    final fit = fitsOf[c.id]!;
    if (fit.isEmpty) {
      withoutLine.add(c);
      continue;
    }
    final l = fit.first;
    if (fit.length > 1 || claimsOf[l.row]!.length > 1) {
      ambiguous.add(c);
      usedRows.addAll(fit.map((x) => x.row));
      continue;
    }
    usedRows.add(l.row);

    final currency = l.currency.isEmpty ? defaultCurrency : l.currency;
    final MatchQuality q;
    if (currency.toUpperCase() != c.currency.toUpperCase()) {
      q = MatchQuality.currencyDiffers;
    } else if ((l.amount - c.amount).abs() > 0.004) {
      q = MatchQuality.amountDiffers;
    } else if (l.date != null &&
        l.date!.difference(c.paidOn).inDays.abs() > 7) {
      q = MatchQuality.dateFar;
    } else {
      q = MatchQuality.agrees;
    }
    matches.add(StatementMatch(claim: c, line: l, quality: q));
  }

  return MatchResult(
    matches: matches,
    ambiguous: ambiguous,
    claimsWithoutLine: withoutLine,
    linesWithoutClaim: [
      for (final l in lines)
        if (!usedRows.contains(l.row)) l,
    ],
  );
}
