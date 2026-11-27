import 'package:choir_management_system/utils/statement_match.dart';
import 'package:flutter_test/flutter_test.dart';

ClaimRef claim(
  String id,
  String ref,
  double amount, {
  String currency = 'TZS',
  DateTime? on,
}) => ClaimRef(
  id: id,
  name: 'Member $id',
  reference: ref,
  amount: amount,
  currency: currency,
  paidOn: on ?? DateTime(2026, 11, 20),
);

final mpesa = <List<String>>[
  ['Account statement'],
  ['Customer: Burka Choir', '', ''],
  [],
  [
    'Receipt No.',
    'Completion Time',
    'Details',
    'Transaction Status',
    'Paid In',
    'Withdrawn',
    'Balance',
  ],
  [
    'QK12AB9XYZ',
    '2026-11-20 09:15:00',
    'Pay Bill from 255755111222 - Asha M',
    'Completed',
    '20,000.00',
    '',
    '120,000.00',
  ],
  [
    'QK55CD1LMN',
    '2026-11-21 10:00:00',
    'Pay Bill from 255755333444',
    'Completed',
    '5,000.00',
    '',
    '125,000.00',
  ],
  [
    'QK77EF2OPQ',
    '2026-11-21 11:00:00',
    'Payment to supplier',
    'Completed',
    '',
    '3,000.00',
    '122,000.00',
  ],
  [
    'QK88GH3RST',
    '2026-11-22 12:00:00',
    'Pay Bill from 255755555666',
    'Failed',
    '7,000.00',
    '',
    '122,000.00',
  ],
];

void main() {
  group('reading a statement', () {
    test('money in is kept, money out and failed rows are skipped', () {
      final p = parseStatement(mpesa);
      expect(p.readable, isTrue);
      expect(p.lines.map((l) => l.reference), ['QK12AB9XYZ', 'QK55CD1LMN']);
      expect(p.lines.first.amount, 20000);
      expect(p.skipped, 2);
    });

    test('the date is read from different styles', () {
      final p = parseStatement([
        ['Date', 'Reference', 'Credit'],
        ['25/11/2026', 'A1', '100'],
        ['2026-11-26', 'A2', '200'],
        ['27-Nov-2026', 'A3', '300'],
      ]);
      expect(p.lines.map((l) => l.date), [
        DateTime(2026, 11, 25),
        DateTime(2026, 11, 26),
        DateTime(2026, 11, 27),
      ]);
    });

    test(
      'a bank statement with one amount column treats negatives as money out',
      () {
        final p = parseStatement([
          ['Date', 'Narration', 'Reference', 'Amount'],
          ['2026-11-20', 'Transfer from Asha', 'FT123456', '15,000'],
          ['2026-11-21', 'Charges', 'CH1', '-500'],
        ]);
        expect(p.lines.single.reference, 'FT123456');
        expect(p.skipped, 1);
      },
    );

    test('a file with no recognisable columns is reported, not guessed', () {
      final p = parseStatement([
        ['apples', 'pears'],
        ['1', '2'],
      ]);
      expect(p.readable, isFalse);
      expect(p.lines, isEmpty);
    });
  });

  group('matching reports to a statement', () {
    final lines = parseStatement(mpesa).lines;

    test('the same reference, amount and date is safe', () {
      final r = matchStatement(lines, [claim('1', 'qk12 ab9xyz', 20000)]);
      expect(r.matches.single.quality, MatchQuality.agrees);
      expect(r.safeMatches, hasLength(1));
      expect(r.linesWithoutClaim.single.reference, 'QK55CD1LMN');
    });

    test('a different amount is shown but never safe', () {
      final r = matchStatement(lines, [claim('1', 'QK12AB9XYZ', 25000)]);
      expect(r.matches.single.quality, MatchQuality.amountDiffers);
      expect(r.safeMatches, isEmpty);
    });

    test('a date more than a week apart is not safe', () {
      final r = matchStatement(lines, [
        claim('1', 'QK12AB9XYZ', 20000, on: DateTime(2026, 10, 1)),
      ]);
      expect(r.matches.single.quality, MatchQuality.dateFar);
    });

    test('a statement in another currency is not safe', () {
      final r = matchStatement(lines, [
        claim('1', 'QK12AB9XYZ', 20000, currency: 'USD'),
      ]);
      expect(r.matches.single.quality, MatchQuality.currencyDiffers);
    });

    test('a claim with no matching line is listed as not found', () {
      final r = matchStatement(lines, [claim('1', 'NOSUCHREF', 1000)]);
      expect(r.matches, isEmpty);
      expect(r.claimsWithoutLine.single.id, '1');
      expect(r.linesWithoutClaim, hasLength(2));
    });

    test('a claim with no reference is never matched', () {
      final r = matchStatement(lines, [claim('1', '', 20000)]);
      expect(r.matches, isEmpty);
      expect(r.claimsWithoutLine, hasLength(1));
    });

    test('a long reference is found inside the details', () {
      final r = matchStatement(
        [
          StatementLine(
            row: 5,
            date: DateTime(2026, 11, 20),
            reference: '',
            details: 'Pay Bill MP260101ABCD from Asha',
            amount: 8000,
            currency: '',
          ),
        ],
        [claim('1', 'MP260101ABCD', 8000)],
      );
      expect(r.matches.single.quality, MatchQuality.agrees);
    });

    test('a short reference is not looked for inside the details', () {
      final r = matchStatement(
        [
          StatementLine(
            row: 5,
            date: null,
            reference: '',
            details: 'Pay Bill 1234 from Asha',
            amount: 8000,
            currency: '',
          ),
        ],
        [claim('1', '1234', 8000)],
      );
      expect(r.matches, isEmpty);
    });

    test('two claims with the same reference are left for the treasurer', () {
      final r = matchStatement(lines, [
        claim('1', 'QK12AB9XYZ', 20000),
        claim('2', 'QK12AB9XYZ', 20000),
      ]);
      expect(r.matches, isEmpty);
      expect(r.ambiguous.map((c) => c.id), ['1', '2']);
    });

    test('references ignore case, spaces and dashes', () {
      expect(normalizeReference(' QK12-ab 9 '), 'qk12ab9');
    });
  });
}
