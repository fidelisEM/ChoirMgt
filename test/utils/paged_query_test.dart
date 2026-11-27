import 'package:choir_management_system/utils/paged_query.dart';
import 'package:flutter_test/flutter_test.dart';

/// A fake table of [n] rows that, like Supabase, never gives more than [cap]
/// rows to one request and counts how many requests were made.
class FakeTable {
  FakeTable(this.n, {this.cap = 1000});

  final int n;
  final int cap;
  int requests = 0;

  Future<List<Map<String, dynamic>>> page(int from, int to) async {
    requests++;
    final end = (to < from + cap - 1 ? to : from + cap - 1);
    return [
      for (var i = from; i <= end && i < n; i++) {'id': i},
    ];
  }
}

void main() {
  test('a list longer than the server limit is read completely', () async {
    final t = FakeTable(2600);
    final rows = await fetchAllRows(t.page);
    expect(rows, hasLength(2600));
    expect(rows.first['id'], 0);
    expect(rows.last['id'], 2599);
  });

  test('no row is read twice or skipped', () async {
    final t = FakeTable(1537);
    final rows = await fetchAllRows(t.page);
    expect({for (final r in rows) r['id']}.length, 1537);
  });

  test(
    'an exact multiple of the page size needs one more request, then stops',
    () async {
      final t = FakeTable(1000);
      final rows = await fetchAllRows(t.page);
      expect(rows, hasLength(1000));
      expect(t.requests, 3);
    },
  );

  test('an empty table gives an empty list after one request', () async {
    final t = FakeTable(0);
    expect(await fetchAllRows(t.page), isEmpty);
    expect(t.requests, 1);
  });

  test('a short list is read in one request', () async {
    final t = FakeTable(40);
    expect(await fetchAllRows(t.page), hasLength(40));
    expect(t.requests, 1);
  });

  test(
    'without paging the same list would have been cut at the server limit',
    () async {
      final t = FakeTable(2600);
      final one = await t.page(0, 99999);
      expect(one, hasLength(1000));
    },
  );

  test('a safety stop ends a runaway read', () async {
    final t = FakeTable(1 << 30);
    final rows = await fetchAllRows(t.page, maxRows: 2000);
    expect(rows, hasLength(2000));
  });
}
