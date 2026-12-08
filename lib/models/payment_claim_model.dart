double _n(Object? v) => ((v ?? 0) as num).toDouble();

enum ClaimStatus {
  pending,
  confirmed,
  rejected,
  cancelled;

  static ClaimStatus from(String s) => ClaimStatus.values.firstWhere(
    (x) => x.name == s,
    orElse: () => ClaimStatus.pending,
  );
}

/// A payment a member says they made, waiting for the treasurer to check it
/// (migration 068). Nothing is paid or counted until it is confirmed.
class PaymentClaim {
  const PaymentClaim({
    required this.id,
    required this.choirId,
    required this.choirName,
    required this.memberId,
    required this.userId,
    required this.amount,
    required this.currency,
    required this.method,
    required this.reference,
    required this.paidOn,
    required this.note,
    required this.proofPath,
    required this.assignmentId,
    required this.status,
    required this.createdAt,
    required this.decidedAt,
    required this.decisionNote,
    required this.paymentId,
  });

  factory PaymentClaim.fromJson(Map<String, dynamic> j) => PaymentClaim(
    id: '${j['id']}',
    choirId: '${j['choir_id']}',
    choirName: '${(j['choirs'] as Map?)?['name'] ?? ''}',
    memberId: '${j['member_id']}',
    userId: '${j['user_id']}',
    amount: _n(j['amount']),
    currency: '${j['currency']}',
    method: '${j['method']}',
    reference: '${j['reference'] ?? ''}',
    paidOn: DateTime.parse('${j['paid_on']}'),
    note: '${j['note'] ?? ''}',
    proofPath: '${j['proof_path'] ?? ''}',
    assignmentId: '${j['intended_assignment_id'] ?? ''}',
    status: ClaimStatus.from('${j['status']}'),
    createdAt: DateTime.tryParse('${j['created_at'] ?? ''}')?.toLocal(),
    decidedAt: DateTime.tryParse('${j['decided_at'] ?? ''}')?.toLocal(),
    decisionNote: '${j['decision_note'] ?? ''}',
    paymentId: '${j['payment_id'] ?? ''}',
  );

  final String id;
  final String choirId;
  final String choirName;
  final String memberId;
  final String userId;
  final double amount;
  final String currency;
  final String method;
  final String reference;
  final DateTime paidOn;
  final String note;
  final String proofPath;
  final String assignmentId;
  final ClaimStatus status;
  final DateTime? createdAt;
  final DateTime? decidedAt;
  final String decisionNote;
  final String paymentId;

  bool get pending => status == ClaimStatus.pending;
}
