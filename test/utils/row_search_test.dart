import 'package:choir_management_system/utils/row_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rows = [
    for (var i = 0; i < 120; i++)
      ('Member $i', i.isEven ? 'Choir A' : 'Choir B'),
  ];
  Iterable<String> text((String, String) r) => [r.$1, r.$2];

  test('shows one page, and counts what is left', () {
    final result = searchRows(rows, '', text, limit: 50);
    expect(result.matches, hasLength(120));
    expect(result.shown, hasLength(50));
    expect(result.remaining, 70);
  });

  test('finds by name or by the second line, ignoring case', () {
    expect(
      searchRows(rows, ' member 7 ', text, limit: 50).matches,
      hasLength(11),
    );
    expect(searchRows(rows, 'choir b', text, limit: 50).matches, hasLength(60));
  });

  test('select all must reach rows beyond the page', () {
    final result = searchRows(rows, 'choir a', text, limit: 10);
    expect(result.shown, hasLength(10));
    expect(result.matches, hasLength(60));
  });

  test('a short result has nothing left', () {
    final result = searchRows(rows, 'member 119', text, limit: 50);
    expect(result.shown, hasLength(1));
    expect(result.remaining, 0);
  });
}
