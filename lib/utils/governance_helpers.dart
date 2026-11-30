import '../models/models.dart';

/// Votes on one resolution.
class VoteTally {
  const VoteTally({
    required this.approve,
    required this.reject,
    required this.abstain,
  });

  factory VoteTally.from(List<ResolutionVote> votes) => VoteTally(
    approve: votes.where((v) => v.vote == 'approve').length,
    reject: votes.where((v) => v.vote == 'reject').length,
    abstain: votes.where((v) => v.vote == 'abstain').length,
  );

  final int approve;
  final int reject;
  final int abstain;

  int get total => approve + reject + abstain;

  /// More approve than reject. Abstentions do not count either way.
  bool get carried => approve > reject;
}

/// Figures for the board dashboard.
class BoardOverview {
  const BoardOverview({
    required this.objectives,
    required this.objectivesProgress,
    required this.pendingResolutions,
    required this.overdueResolutions,
    required this.highRisks,
    this.nextMeeting,
  });

  factory BoardOverview.from({
    required List<BoardObjective> objectives,
    required List<BoardResolution> resolutions,
    required List<BoardRisk> risks,
    required List<BoardMeeting> meetings,
    required DateTime now,
    required int year,
  }) {
    final thisYear = objectives
        .where((o) => o.year == year && o.status != 'dropped')
        .toList();
    final upcoming = meetings.where((m) => m.heldAt.isAfter(now)).toList()
      ..sort((a, b) => a.heldAt.compareTo(b.heldAt));
    return BoardOverview(
      objectives: thisYear.length,
      objectivesProgress: thisYear.isEmpty
          ? 0
          : (thisYear.fold<int>(0, (sum, o) => sum + o.progress) /
                    thisYear.length)
                .round(),
      pendingResolutions: resolutions
          .where((r) => r.status == ResolutionStatus.proposed)
          .length,
      overdueResolutions: resolutions.where((r) => r.isOverdue(now)).length,
      highRisks: risks.where((r) => r.isOpen && r.level == 'high').length,
      nextMeeting: upcoming.isEmpty ? null : upcoming.first,
    );
  }

  /// This year's objectives that have not been dropped.
  final int objectives;

  /// Their average progress, 0 to 100.
  final int objectivesProgress;
  final int pendingResolutions;
  final int overdueResolutions;
  final int highRisks;
  final BoardMeeting? nextMeeting;
}
