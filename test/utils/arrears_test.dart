import 'package:choir_management_system/models/arrears_model.dart';
import 'package:choir_management_system/utils/arrears_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

ArrearsReport sample() => ArrearsReport.fromJson({
  'currency': 'TZS',
  'as_of': '2026-11-27',
  'level': 'parish',
  'buckets': [
    {
      'bucket': 'current',
      'members': 2,
      'member_amount': 20000,
      'choirs': 0,
      'choir_amount': 0,
    },
    {
      'bucket': 'd1_30',
      'members': 1,
      'member_amount': 5000,
      'choirs': 1,
      'choir_amount': 30000,
    },
    {
      'bucket': 'd31_90',
      'members': 0,
      'member_amount': 0,
      'choirs': 0,
      'choir_amount': 0,
    },
    {
      'bucket': 'd91',
      'members': 1,
      'member_amount': 9000,
      'choirs': 0,
      'choir_amount': 0,
    },
  ],
  'members': [
    {
      'member_id': 'a',
      'name': 'Asha',
      'choir': 'Burka',
      'owed': 9000,
      'contributions': 2,
      'oldest_due': '2026-06-01',
      'days_late': 179,
      'bucket': 'd91',
      'reachable': true,
    },
    {
      'member_id': 'b',
      'name': 'Baraka',
      'choir': 'Burka',
      'owed': 5000,
      'contributions': 1,
      'oldest_due': '2026-11-10',
      'days_late': 17,
      'bucket': 'd1_30',
      'reachable': false,
    },
  ],
  'choirs': [
    {
      'choir_id': 'c',
      'name': 'Moshi',
      'owed': 30000,
      'contributions': 1,
      'oldest_due': '2026-11-01',
      'days_late': 26,
      'bucket': 'd1_30',
    },
  ],
});

String t(String k) => k;

void main() {
  final asOf = DateTime(2026, 11, 27);

  test('how late someone is decides the group, like the database', () {
    expect(bucketFor(null, asOf), ArrearsBucket.current);
    expect(bucketFor(DateTime(2026, 11, 27), asOf), ArrearsBucket.current);
    expect(bucketFor(DateTime(2026, 12, 5), asOf), ArrearsBucket.current);
    expect(bucketFor(DateTime(2026, 11, 26), asOf), ArrearsBucket.d1to30);
    expect(bucketFor(DateTime(2026, 10, 28), asOf), ArrearsBucket.d1to30);
    expect(bucketFor(DateTime(2026, 10, 27), asOf), ArrearsBucket.d31to90);
    expect(bucketFor(DateTime(2026, 8, 29), asOf), ArrearsBucket.d31to90);
    expect(bucketFor(DateTime(2026, 8, 28), asOf), ArrearsBucket.d91plus);
  });

  test('only a late group can be reminded', () {
    expect(ArrearsBucket.current.isLate, isFalse);
    expect(ArrearsBucket.d1to30.isLate, isTrue);
    expect(ArrearsBucket.d91plus.isLate, isTrue);
  });

  test('totals add members and choirs of a group', () {
    final r = sample();
    final g = r.totalFor(ArrearsBucket.d1to30);
    expect(g.people, 2);
    expect(g.amount, 35000);
    expect(r.totalPeople, 5);
    expect(r.totalOwed, 64000);
  });

  test('a group lists its choirs first, then its members', () {
    final r = sample();
    final names = r.inBucket(ArrearsBucket.d1to30).map((x) => x.name).toList();
    expect(names, ['Moshi', 'Baraka']);
  });

  test('someone without an account is marked as not reachable', () {
    final r = sample();
    expect(r.members.firstWhere((m) => m.name == 'Baraka').reachable, isFalse);
    expect(r.members.firstWhere((m) => m.name == 'Asha').reachable, isTrue);
  });

  test('the sheet has a summary with a total, then choirs and members', () {
    final s = arrearsSections(sample(), t);
    expect(s.map((x) => x.title), ['arSummary', 'arChoirs', 'arrMembers']);
    expect(s.first.rows.last, ['arTotal', '5', '64,000']);
    expect(s.last.rows.first, [
      'Asha',
      'Burka',
      'arBucket_d91',
      '1 Jun 2026',
      '179',
      '9,000',
    ]);
  });

  test('an empty report has just its summary', () {
    final e = ArrearsReport.fromJson({
      'currency': 'TZS',
      'as_of': '2026-11-27',
      'buckets': [],
      'members': [],
      'choirs': [],
    });
    expect(e.totalPeople, 0);
    expect(arrearsSections(e, t), hasLength(1));
  });

  test('the outcome of sending reminders is read', () {
    final o = ReminderOutcome.fromJson({
      'sent': 3,
      'skipped': 1,
      'unreachable': 2,
    });
    expect([o.sent, o.skipped, o.unreachable], [3, 1, 2]);
  });
}
