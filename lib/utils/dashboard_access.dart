import '../models/activity_model.dart';
import 'choir_permissions.dart';

/// What of one choir's figures a person may see, worked out from what they
/// may do in that choir. The database enforces the same limits when the
/// figures are read; this keeps the screen from asking for, or showing, what
/// would only come back empty and look like zero.
///
/// Roles follow what their permissions allow: the choir Admin sees all of it,
/// the Chairperson and Secretary see membership, join requests, attendance
/// and events, the Treasurer sees money and events, and a person with no
/// staff right sees none of it (they have their own dashboard).
class ChoirAccess {
  const ChoirAccess({
    this.members = false,
    this.requests = false,
    this.attendance = false,
    this.finance = false,
    this.events = false,
  });

  factory ChoirAccess.from(Set<ChoirPermission> p) => ChoirAccess(
    members:
        p.contains(ChoirPermission.manageMembers) ||
        p.contains(ChoirPermission.approveJoinRequests),
    requests: p.contains(ChoirPermission.approveJoinRequests),
    attendance: p.contains(ChoirPermission.takeAttendance),
    // Money is for those who manage payments, not for everyone who reads
    // reports.
    finance: p.contains(ChoirPermission.managePayments),
    // Staff see the choir's upcoming events with the figures; plain members
    // have their own events card.
    events: p.isNotEmpty,
  );

  final bool members;
  final bool requests;
  final bool attendance;
  final bool finance;
  final bool events;

  bool get any => members || requests || attendance || finance || events;

  /// Whether this person may see an activity of [type].
  bool allows(ActivityType type) {
    switch (type) {
      case ActivityType.memberJoined:
      case ActivityType.memberLeft:
      case ActivityType.userPromoted:
      case ActivityType.userDemoted:
        return members;
      case ActivityType.joinApproved:
        return requests;
      case ActivityType.paymentReceived:
        return finance;
      case ActivityType.attendanceRecorded:
        return attendance;
      case ActivityType.eventCreated:
      case ActivityType.choirUpdated:
      case ActivityType.songAdded:
        return events;
    }
  }
}

/// A shortcut on the dashboard.
enum DashAction {
  registerMember,
  manageMembers,
  approveJoinRequests,
  takeAttendance,
  recordPayment,
  createEvent,
  addSong,
  viewReports,
}

/// The shortcuts a person with [p] may use, in the order they are shown.
List<DashAction> dashActionsFor(Set<ChoirPermission> p) {
  final staff = p.isNotEmpty;
  return [
    if (p.contains(ChoirPermission.manageMembers)) ...[
      DashAction.registerMember,
      DashAction.manageMembers,
    ],
    if (p.contains(ChoirPermission.approveJoinRequests))
      DashAction.approveJoinRequests,
    if (p.contains(ChoirPermission.takeAttendance)) DashAction.takeAttendance,
    if (p.contains(ChoirPermission.managePayments)) DashAction.recordPayment,
    if (p.contains(ChoirPermission.manageEvents) ||
        p.contains(ChoirPermission.manageCommitteeEvents) ||
        p.contains(ChoirPermission.manageRehearsals))
      DashAction.createEvent,
    if (staff) DashAction.addSong,
    if (p.contains(ChoirPermission.viewReports)) DashAction.viewReports,
  ];
}
