/// A debt that was written off, in whole or in part (migration 072).
class Waiver {
  const Waiver({
    required this.id,
    required this.kind,
    required this.contributionId,
    required this.assignmentId,
    required this.amount,
    required this.currency,
    required this.dueBefore,
    required this.reason,
    required this.createdAt,
    required this.undoneAt,
    required this.undoReason,
  });

  factory Waiver.fromJson(Map<String, dynamic> j) => Waiver(
    id: '${j['id']}',
    kind: '${j['kind']}',
    contributionId: '${j['contribution_id']}',
    assignmentId:
        '${j['member_assignment_id'] ?? j['choir_assignment_id'] ?? ''}',
    amount: ((j['amount'] ?? 0) as num).toDouble(),
    currency: '${j['currency']}',
    dueBefore: ((j['due_before'] ?? 0) as num).toDouble(),
    reason: '${j['reason'] ?? ''}',
    createdAt: DateTime.tryParse('${j['created_at'] ?? ''}')?.toLocal(),
    undoneAt: DateTime.tryParse('${j['undone_at'] ?? ''}')?.toLocal(),
    undoReason: '${j['undo_reason'] ?? ''}',
  );

  final String id;

  /// 'member' or 'choir'.
  final String kind;
  final String contributionId;
  final String assignmentId;
  final double amount;
  final String currency;
  final double dueBefore;
  final String reason;
  final DateTime? createdAt;
  final DateTime? undoneAt;
  final String undoReason;

  bool get undone => undoneAt != null;
}
