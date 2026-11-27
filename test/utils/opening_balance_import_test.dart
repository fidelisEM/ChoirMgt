import 'package:choir_management_system/utils/opening_balance_import.dart';
import 'package:flutter_test/flutter_test.dart';

const asha = OpeningMember(id: 'a', name: 'Asha Mwita', registration: 'CH-001');
const baraka = OpeningMember(
  id: 'b',
  name: 'Baraka Joseph',
  registration: 'CH-002',
);
const joseph1 = OpeningMember(
  id: 'c',
  name: 'Joseph Komba',
  registration: 'CH-003',
);
const joseph2 = OpeningMember(
  id: 'd',
  name: 'joseph  komba',
  registration: 'CH-004',
);
final members = [asha, baraka, joseph1, joseph2];

OpeningImport run(List<List<String>> rows, {String currency = 'TZS'}) =>
    parseOpeningRows(rows, members, currency: currency);

void main() {
  test('amounts are read the way people write them', () {
    expect(parseOpeningAmount('12,500'), 12500);
    expect(parseOpeningAmount('TZS 12 500'), 12500);
    expect(parseOpeningAmount(' 12500.50 '), 12500.5);
    expect(parseOpeningAmount('0'), isNull);
    expect(parseOpeningAmount('-5'), isNull);
    expect(parseOpeningAmount('abc'), isNull);
    expect(parseOpeningAmount(''), isNull);
    expect(parseOpeningAmount('99999999999'), isNull);
  });

  test('members are found by registration number first', () {
    final r = run([
      ['Registration number', 'Name', 'Amount owed'],
      ['ch-001', 'someone else', '5,000'],
    ]);
    expect(r.lines.single.member.id, 'a');
    expect(r.lines.single.amount, 5000);
    expect(r.problems, isEmpty);
  });

  test('a name is used only when exactly one member has it', () {
    final r = run([
      ['Name', 'Amount'],
      ['Baraka Joseph', '3000'],
      ['Joseph Komba', '4000'],
    ]);
    expect(r.lines.single.member.id, 'b');
    expect(r.problems.single.reason, 'obAmbiguous');
    expect(r.problems.single.line, 3);
  });

  test('a member who is not found is reported, never guessed', () {
    final r = run([
      ['Name', 'Amount'],
      ['Asha Mwitaa', '1000'],
    ]);
    expect(r.lines, isEmpty);
    expect(r.problems.single.reason, 'obUnmatched');
  });

  test(
    'without a header the first column is the member, the second the amount',
    () {
      final r = run([
        ['CH-002', '2,000'],
        ['Asha Mwita', '1,500'],
      ]);
      expect(r.lines.map((l) => l.member.id), ['b', 'a']);
      expect(r.total, 3500);
    },
  );

  test('a member listed twice is imported once and the repeat is reported', () {
    final r = run([
      ['Name', 'Amount'],
      ['Asha Mwita', '1000'],
      ['CH-001', '2000'],
    ]);
    expect(r.lines.single.amount, 1000);
    expect(r.problems.single.reason, 'obDuplicate');
  });

  test('a bad amount is reported, an empty one is skipped quietly', () {
    final r = run([
      ['Registration number', 'Name', 'Amount owed'],
      ['CH-001', 'Asha Mwita', 'lots'],
      ['CH-002', 'Baraka Joseph', ''],
      ['', '', ''],
    ]);
    expect(r.lines, isEmpty);
    expect(r.problems, hasLength(1));
    expect(r.problems.single.reason, 'obBadAmount');
  });

  test('a currency column that disagrees is reported', () {
    final r = run([
      ['Name', 'Amount', 'Currency'],
      ['Asha Mwita', '10', 'USD'],
      ['Baraka Joseph', '1000', 'tzs'],
    ]);
    expect(r.lines.single.member.id, 'b');
    expect(r.problems.single.reason, 'obCurrency');
  });

  test('the amounts by member are ready to create the contribution', () {
    final r = run([
      ['CH-001', '1000'],
      ['CH-002', '2500'],
    ]);
    expect(r.amountByMember, {'a': 1000, 'b': 2500});
  });

  test('the template lists every member with an empty amount', () {
    final t = openingTemplateRows([asha, baraka]);
    expect(t.first, ['Registration number', 'Name', 'Amount owed']);
    expect(t[1], ['CH-001', 'Asha Mwita', '']);
    expect(t, hasLength(3));
  });

  test('an empty file gives nothing', () {
    final r = run([]);
    expect(r.lines, isEmpty);
    expect(r.problems, isEmpty);
  });
}
