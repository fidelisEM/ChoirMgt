import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/screens/member/announcements_screen.dart';
import 'package:choir_management_system/utils/member_summaries.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AttendanceSummary', () {
    test('counts each status and the rate counts late as attended', () {
      final summary = AttendanceSummary.fromRows([
        {'status': 'present'},
        {'status': 'present'},
        {'status': 'late'},
        {'status': 'absent'},
      ]);
      expect(summary.present, 2);
      expect(summary.late, 1);
      expect(summary.absent, 1);
      expect(summary.total, 4);
      expect(summary.rate, 75);
    });

    test('has a zero rate and no division by zero when empty', () {
      final summary = AttendanceSummary.fromRows([]);
      expect(summary.total, 0);
      expect(summary.rate, 0);
    });
  });

  group('ContributionSummary', () {
    test('adds up completed payments by type and keeps pending apart', () {
      final summary = ContributionSummary.fromRows([
        {
          'amount': 60000,
          'status': 'completed',
          'type': 'monthly',
          'currency': 'TZS',
        },
        {'amount': 20000, 'status': 'completed', 'type': 'special'},
        {'amount': 10000, 'status': 'completed', 'type': 'monthly'},
        {'amount': 5000, 'status': 'pending', 'type': 'monthly'},
        {'amount': 7000, 'status': 'failed', 'type': 'monthly'},
        {'amount': 3000, 'status': 'refunded', 'type': 'monthly'},
      ]);
      expect(summary.totalPaid, 90000);
      expect(summary.pending, 5000);
      expect(summary.byType, {'monthly': 70000, 'special': 20000});
      expect(summary.currency, 'TZS');
    });

    test('defaults to TZS when no row names a currency', () {
      expect(ContributionSummary.fromRows([]).currency, 'TZS');
    });
  });

  test('formatMoney groups thousands', () {
    expect(formatMoney(110000, 'TZS'), 'TZS 110,000');
    expect(formatMoney(0, 'TZS'), 'TZS 0');
  });

  group('announcements for a member', () {
    MessageModel message(String type, {List<String> recipients = const []}) =>
        MessageModel(
          id: type,
          choirId: 'c',
          senderId: 's',
          senderName: 'S',
          subject: type,
          content: '',
          type: type,
          recipients: recipients,
          createdAt: DateTime(2026),
        );

    test('hides discussions and messages meant for other people', () {
      final shown = announcementsForMember([
        message('announcement'),
        message('discussion'),
        message('reminder', recipients: ['me']),
        message('urgent', recipients: ['someone-else']),
      ], 'me');
      expect(shown.map((m) => m.type), ['announcement', 'reminder']);
    });
  });
}
