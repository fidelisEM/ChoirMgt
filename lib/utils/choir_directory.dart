import '../models/choir_model.dart';

/// Which choirs the list shows, by the person's relation to them.
enum ChoirFilter { all, mine, managed, available, pending }

/// How one person stands with one choir. Exactly one applies, so a card never
/// offers conflicting actions (nobody is asked to join a choir they are in).
enum ChoirRelation {
  /// They run it, or their role lets them manage it.
  manager,

  /// They belong to it.
  member,

  /// They asked to join and are waiting.
  pending,

  /// They could ask to join.
  available,

  /// The choir is switched off and they are not in it.
  closed,
}

/// What a choir card can offer.
enum ChoirAction {
  openDashboard,
  viewChoir,
  viewDetails,
  requestToJoin,
  cancelRequest,
  manage,
  viewMembers,
  manageRequests,
}

ChoirRelation relationOf({
  required ChoirModel choir,
  required bool isMember,
  required bool isManager,
  required bool hasPending,
}) {
  if (isManager) return ChoirRelation.manager;
  if (isMember) return ChoirRelation.member;
  if (hasPending) return ChoirRelation.pending;
  return choir.isActive && choir.acceptsRequests
      ? ChoirRelation.available
      : ChoirRelation.closed;
}

/// The actions for [relation], in the order shown. Managing is offered only to
/// managers, and answering requests only to those who may.
List<ChoirAction> actionsFor(
  ChoirRelation relation, {
  bool canApproveRequests = false,
}) {
  switch (relation) {
    case ChoirRelation.manager:
      return [
        ChoirAction.openDashboard,
        ChoirAction.manage,
        ChoirAction.viewMembers,
        if (canApproveRequests) ChoirAction.manageRequests,
      ];
    case ChoirRelation.member:
      return [ChoirAction.openDashboard, ChoirAction.viewChoir];
    case ChoirRelation.pending:
      return [ChoirAction.viewDetails, ChoirAction.cancelRequest];
    case ChoirRelation.available:
      return [ChoirAction.viewDetails, ChoirAction.requestToJoin];
    case ChoirRelation.closed:
      return [ChoirAction.viewDetails];
  }
}

/// Whether the member count may be shown: to people in the choir, not to
/// someone only browsing.
bool mayShowMemberCount(ChoirRelation relation) =>
    relation == ChoirRelation.manager || relation == ChoirRelation.member;

/// The `or` filter for a search box, so the database does the searching: the
/// name, acronym, parish, diocese, decania, country and place contain the
/// text. A code such as `KTB-001` finds that choir by acronym and number.
/// Returns null for an empty search.
String? choirSearchFilter(String query) {
  // Characters that are wildcards or break the filter's own syntax.
  final text = query.trim().replaceAll(RegExp(r'[%*,()\\"]'), ' ').trim();
  if (text.isEmpty) return null;
  final code = RegExp(r'^([A-Za-z0-9]{2,8})-(\d{1,4})$').firstMatch(text);
  final parts = [
    for (final column in const [
      'name',
      'acronym',
      'parish',
      'diocese',
      'decania',
      'country',
      'location',
      'description',
    ])
      '$column.ilike.*$text*',
    if (code != null)
      'and(acronym.ilike.${code.group(1)},choir_number.eq.${int.parse(code.group(2)!)})',
  ];
  return parts.join(',');
}
