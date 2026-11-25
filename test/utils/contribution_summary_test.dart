import 'package:choir_management_system/models/contribution_model.dart';
import 'package:choir_management_system/utils/contribution_summary.dart';
import 'package:flutter_test/flutter_test.dart';

ContributionBalance bal(
  String member,
  ContributionKind kind,
  double due,
  double paid, {
  String currency = 'TZS',
  bool active = true,
  DateTime? dueDate,
}) => ContributionBalance(
  assignmentId: '$member-$kind-$due',
  contributionId: 'c-$kind',
  choirId: 'ch',
  memberId: member,
  kind: kind,
  title: 't',
  currency: currency,
  active: active,
  due: due,
  paid: paid,
  dueDate: dueDate,
);

void main() {
  choirTests();
  test('outstanding is due minus allocated payments, never below zero', () {
    expect(bal('a', ContributionKind.monthly, 5000, 2000).outstanding, 3000);
    expect(bal('a', ContributionKind.monthly, 5000, 5000).outstanding, 0);
    expect(bal('a', ContributionKind.monthly, 5000, 6000).outstanding, 0);
  });

  test('state is unpaid, partial or paid', () {
    expect(bal('a', ContributionKind.monthly, 100, 0).state, PayState.unpaid);
    expect(bal('a', ContributionKind.monthly, 100, 40).state, PayState.partial);
    expect(bal('a', ContributionKind.monthly, 100, 100).state, PayState.paid);
  });

  test('a member with no contributions has no figures, not invented ones', () {
    expect(summariseByMember(const []), isEmpty);
  });

  test('monthly and special are kept apart for each member', () {
    final s = summariseByMember([
      bal('a', ContributionKind.monthly, 5000, 5000),
      bal('a', ContributionKind.monthly, 5000, 0),
      bal('a', ContributionKind.special, 20000, 5000),
      bal('b', ContributionKind.monthly, 5000, 0),
    ]);
    final a = s['a']!;
    expect(a.monthly.due, 10000);
    expect(a.monthly.paid, 5000);
    expect(a.monthly.outstanding, 5000);
    expect(a.special.outstanding, 15000);
    expect(a.due, 30000);
    expect(a.paid, 10000);
    expect(a.outstanding, 20000);
    expect(s['b']!.special.due, 0);
  });

  test('cancelled contributions and other currencies are not added in', () {
    final s = summariseByMember([
      bal('a', ContributionKind.monthly, 5000, 0, active: false),
      bal('a', ContributionKind.special, 100, 0, currency: 'USD'),
      bal('a', ContributionKind.special, 7000, 1000),
    ]);
    expect(s['a']!.due, 7000);
    expect(s['a']!.hasOtherCurrencies, isTrue);
  });

  test('totals are kept per currency', () {
    final t = totalsByCurrency([
      bal('a', ContributionKind.monthly, 5000, 1000),
      bal('b', ContributionKind.monthly, 5000, 5000),
      bal('a', ContributionKind.special, 50, 0, currency: 'USD'),
    ]);
    expect(t['TZS']!.due, 10000);
    expect(t['TZS']!.outstanding, 4000);
    expect(t['USD']!.due, 50);
    expect(
      totalsByCurrency([
        bal('a', ContributionKind.monthly, 1, 0),
        bal('a', ContributionKind.special, 9, 0),
      ], kind: ContributionKind.special)['TZS']!.due,
      9,
    );
  });

  test('filters pick by kind and by how much is paid', () {
    final unpaid = bal('a', ContributionKind.monthly, 100, 0);
    final partial = bal('a', ContributionKind.special, 100, 50);
    expect(matchesFilter(unpaid, ContributionFilter.unpaid), isTrue);
    expect(matchesFilter(unpaid, ContributionFilter.partial), isFalse);
    expect(matchesFilter(partial, ContributionFilter.partial), isTrue);
    expect(matchesFilter(partial, ContributionFilter.special), isTrue);
    expect(matchesFilter(partial, ContributionFilter.monthly), isFalse);
  });

  test('overdue only when past the deadline and not fully paid', () {
    final now = DateTime(2026, 11, 25);
    final late = bal(
      'a',
      ContributionKind.monthly,
      100,
      10,
      dueDate: DateTime(2026, 11, 1),
    );
    final done = bal(
      'a',
      ContributionKind.monthly,
      100,
      100,
      dueDate: DateTime(2026, 11, 1),
    );
    final future = bal(
      'a',
      ContributionKind.monthly,
      100,
      0,
      dueDate: DateTime(2026, 12, 1),
    );
    expect(late.isOverdue(now), isTrue);
    expect(done.isOverdue(now), isFalse);
    expect(future.isOverdue(now), isFalse);
  });
}

void choirTests() {
  ChoirContributionBalance choir(
    double due,
    double paid, {
    bool active = true,
  }) => ChoirContributionBalance(
    assignmentId: 'a',
    contributionId: 'c',
    choirId: 'x',
    choirName: 'Choir X',
    kind: ContributionKind.special,
    title: 't',
    currency: 'TZS',
    active: active,
    due: due,
    paid: paid,
  );

  test(
    'a choir obligation uses the same totals and states as a member one',
    () {
      final t = totalsByCurrency([choir(100000, 40000), choir(50000, 50000)]);
      expect(t['TZS']!.due, 150000);
      expect(t['TZS']!.paid, 90000);
      expect(t['TZS']!.outstanding, 60000);
      expect(choir(100, 0).state, PayState.unpaid);
      expect(choir(100, 50).state, PayState.partial);
      expect(choir(100, 100).state, PayState.paid);
      expect(matchesFilter(choir(100, 50), ContributionFilter.special), isTrue);
    },
  );

  test('choir obligations are never mixed into members totals', () {
    final memberTotals = totalsByCurrency([
      bal('a', ContributionKind.monthly, 5000, 0),
    ]);
    totalsByCurrency([choir(100000, 0)]);
    expect(memberTotals['TZS']!.due, 5000);
  });
}
