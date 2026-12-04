import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/utils/governance_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

ResolutionVote vote(String v) =>
    ResolutionVote(resolutionId: 'r', userId: v, vote: v);

BoardResolution resolution(ResolutionStatus status, {DateTime? deadline}) =>
    BoardResolution(
      id: 'r',
      choirId: 'c',
      title: 't',
      status: status,
      deadline: deadline,
    );

BoardObjective objective(
  int progress, {
  int year = 2026,
  String status = 'planned',
}) => BoardObjective(
  id: 'o',
  choirId: 'c',
  year: year,
  title: 't',
  progress: progress,
  status: status,
);

BoardRisk risk(int likelihood, int impact, {String status = 'open'}) =>
    BoardRisk(
      id: 'k',
      choirId: 'c',
      title: 't',
      likelihood: likelihood,
      impact: impact,
      status: status,
    );

void main() {
  group('VoteTally', () {
    test('counts the votes', () {
      final tally = VoteTally.from([
        vote('approve'),
        vote('approve'),
        vote('reject'),
        vote('abstain'),
      ]);
      expect(tally.approve, 2);
      expect(tally.reject, 1);
      expect(tally.abstain, 1);
      expect(tally.total, 4);
      expect(tally.carried, isTrue);
    });

    test('a tie is not carried, and abstentions do not decide', () {
      expect(
        VoteTally.from([vote('approve'), vote('reject')]).carried,
        isFalse,
      );
      expect(
        VoteTally.from([vote('abstain'), vote('abstain')]).carried,
        isFalse,
      );
      expect(VoteTally.from([]).carried, isFalse);
    });
  });

  group('BoardRisk', () {
    test('scores and rates a risk', () {
      expect(risk(1, 1).level, 'low');
      expect(risk(1, 2).level, 'low');
      expect(risk(2, 2).level, 'medium');
      expect(risk(3, 2).level, 'high');
      expect(risk(3, 3).score, 9);
    });

    test('a closed risk is not open', () {
      expect(risk(3, 3, status: 'closed').isOpen, isFalse);
      expect(risk(3, 3, status: 'mitigating').isOpen, isTrue);
    });
  });

  group('BoardResolution', () {
    final now = DateTime(2026, 11, 20);

    test(
      'is overdue when approved, not carried out, and past its deadline',
      () {
        expect(
          resolution(
            ResolutionStatus.approved,
            deadline: DateTime(2026, 11, 1),
          ).isOverdue(now),
          isTrue,
        );
        expect(
          resolution(
            ResolutionStatus.implemented,
            deadline: DateTime(2026, 11, 1),
          ).isOverdue(now),
          isFalse,
        );
        expect(resolution(ResolutionStatus.approved).isOverdue(now), isFalse);
      },
    );
  });

  group('BoardOverview', () {
    test('summarises the board dashboard', () {
      final now = DateTime(2026, 11, 20);
      final overview = BoardOverview.from(
        objectives: [
          objective(40),
          objective(80),
          objective(100, status: 'dropped'),
          objective(10, year: 2025),
        ],
        resolutions: [
          resolution(ResolutionStatus.proposed),
          resolution(
            ResolutionStatus.approved,
            deadline: DateTime(2026, 11, 1),
          ),
        ],
        risks: [
          risk(3, 3),
          risk(1, 1),
          risk(3, 3, status: 'closed'),
        ],
        meetings: [
          BoardMeeting(
            id: 'm1',
            choirId: 'c',
            title: 'Past',
            heldAt: DateTime(2026, 11, 1),
          ),
          BoardMeeting(
            id: 'm2',
            choirId: 'c',
            title: 'Next',
            heldAt: DateTime(2026, 12, 5),
          ),
          BoardMeeting(
            id: 'm3',
            choirId: 'c',
            title: 'Later',
            heldAt: DateTime(2027, 1, 5),
          ),
        ],
        now: now,
        year: 2026,
      );
      expect(overview.objectives, 2);
      expect(overview.objectivesProgress, 60);
      expect(overview.pendingResolutions, 1);
      expect(overview.overdueResolutions, 1);
      expect(overview.highRisks, 1);
      expect(overview.nextMeeting!.title, 'Next');
    });

    test('is empty when there is nothing', () {
      final overview = BoardOverview.from(
        objectives: [],
        resolutions: [],
        risks: [],
        meetings: [],
        now: DateTime(2026),
        year: 2026,
      );
      expect(overview.objectivesProgress, 0);
      expect(overview.nextMeeting, isNull);
    });
  });
}
