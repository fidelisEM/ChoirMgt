import 'package:choir_management_system/utils/handover_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

HandoverSummary summary({
  int waiting = 0,
  int review = 0,
  DateTime? lastClosed,
  DateTime? date,
}) => HandoverSummary(
  choirName: 'Burka Choir',
  date: date ?? DateTime(2026, 11, 27),
  treasurers: const ['Asha Mwita · Treasurer'],
  outstanding: const {'TZS': 120000, 'USD': 50},
  cashBalances: const {'TZS': 450000},
  lastClosed: lastClosed,
  waitingReports: waiting,
  paymentsToReview: review,
  schedules: const ['Monthly dues'],
  paymentMethods: const ['M-Pesa 0755 111 222'],
);

String t(String k) => k;

void main() {
  test(
    'nothing to clear when everything is done and the book is closed to yesterday',
    () {
      expect(
        handoverAttention(summary(lastClosed: DateTime(2026, 11, 26))),
        isEmpty,
      );
    },
  );

  test('waiting reports and payments to review must be cleared', () {
    final a = handoverAttention(
      summary(waiting: 2, review: 1, lastClosed: DateTime(2026, 11, 26)),
    );
    expect(a, ['hoReports', 'hoReview']);
  });

  test('a cash book never closed, or closed long ago, must be closed', () {
    expect(handoverAttention(summary()), ['hoCashNotClosed']);
    expect(handoverAttention(summary(lastClosed: DateTime(2026, 11, 20))), [
      'hoCashNotClosed',
    ]);
  });

  test('closed today is fine too', () {
    expect(
      handoverAttention(summary(lastClosed: DateTime(2026, 11, 27))),
      isEmpty,
    );
  });

  test(
    'the sheet lists the choir, who holds access, balances and what is set up',
    () {
      final s = handoverSections(
        summary(lastClosed: DateTime(2026, 11, 26)),
        t,
      );
      expect(s.map((x) => x.title), [
        'hoSheetTitle',
        'hoCash',
        'hoOwed',
        'scTitleScreen',
        'piTitle',
      ]);
      expect(s.first.rows.first, ['choir', 'Burka Choir']);
      expect(s.first.rows[2][1], 'Asha Mwita · Treasurer');
      expect(s[1].rows.single, ['TZS', '450,000']);
      expect(s[2].rows, [
        ['TZS', '120,000'],
        ['USD', '50'],
      ]);
    },
  );

  test('sections with nothing in them are left out', () {
    final s = handoverSections(
      HandoverSummary(
        choirName: 'X',
        date: DateTime(2026, 11, 27),
        treasurers: const [],
        outstanding: const {},
        cashBalances: const {},
        lastClosed: null,
        waitingReports: 0,
        paymentsToReview: 0,
        schedules: const [],
        paymentMethods: const [],
      ),
      t,
    );
    expect(s, hasLength(1));
    expect(s.first.rows[2][1], 'hoNone');
  });
}
