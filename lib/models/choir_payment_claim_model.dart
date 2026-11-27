import 'payment_claim_model.dart';

/// A payment a choir says it made to a wider unit, waiting for that unit's
/// treasurer to check it (migration 072).
class ChoirPaymentClaim {
  const ChoirPaymentClaim({
    required this.id,
    required this.choirId,
    required this.choirName,
    required this.assignmentId,
    required this.contributionTitle,
    required this.amount,
    required this.currency,
    required this.method,
    required this.reference,
    required this.paidOn,
    required this.note,
    required this.proofPath,
    required this.status,
    required this.decisionNote,
  });

  factory ChoirPaymentClaim.fromJson(Map<String, dynamic> j) {
    final assignment = j['contribution_choir_assignments'] as Map?;
    final contribution = assignment?['contributions'] as Map?;
    return ChoirPaymentClaim(
      id: '${j['id']}',
      choirId: '${j['choir_id']}',
      choirName: '${(j['choirs'] as Map?)?['name'] ?? ''}',
      assignmentId: '${j['assignment_id']}',
      contributionTitle: '${contribution?['title'] ?? ''}',
      amount: ((j['amount'] ?? 0) as num).toDouble(),
      currency: '${j['currency']}',
      method: '${j['method']}',
      reference: '${j['reference'] ?? ''}',
      paidOn: DateTime.parse('${j['paid_on']}'),
      note: '${j['note'] ?? ''}',
      proofPath: '${j['proof_path'] ?? ''}',
      status: ClaimStatus.from('${j['status']}'),
      decisionNote: '${j['decision_note'] ?? ''}',
    );
  }

  final String id;
  final String choirId;
  final String choirName;
  final String assignmentId;
  final String contributionTitle;
  final double amount;
  final String currency;
  final String method;
  final String reference;
  final DateTime paidOn;
  final String note;
  final String proofPath;
  final ClaimStatus status;
  final String decisionNote;

  bool get pending => status == ClaimStatus.pending;
}
