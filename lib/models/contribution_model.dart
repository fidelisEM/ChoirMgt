/// What a contribution is for: a month's dues or a special collection.
enum ContributionKind { monthly, special }

ContributionKind contributionKindFrom(String? value) =>
    value == 'special' ? ContributionKind.special : ContributionKind.monthly;

/// A contribution the choir has asked for (migration 045).
class Contribution {
  const Contribution({
    required this.id,
    required this.choirId,
    required this.kind,
    required this.title,
    this.description = '',
    this.periodStart,
    this.dueDate,
    this.currency = 'TZS',
    this.defaultAmount,
    this.active = true,
    required this.createdAt,
  });

  factory Contribution.fromJson(Map<String, dynamic> json) => Contribution(
    id: (json['id'] ?? '') as String,
    choirId: (json['choir_id'] ?? '') as String,
    kind: contributionKindFrom(json['kind'] as String?),
    title: (json['title'] ?? '') as String,
    description: (json['description'] ?? '') as String,
    periodStart: DateTime.tryParse('${json['period_start'] ?? ''}'),
    dueDate: DateTime.tryParse('${json['due_date'] ?? ''}'),
    currency: ((json['currency'] ?? 'TZS') as String),
    defaultAmount: (json['default_amount'] as num?)?.toDouble(),
    active: (json['status'] ?? 'active') == 'active',
    createdAt:
        DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal() ??
        DateTime.now(),
  );

  final String id;
  final String choirId;
  final ContributionKind kind;
  final String title;
  final String description;
  final DateTime? periodStart;
  final DateTime? dueDate;
  final String currency;
  final double? defaultAmount;
  final bool active;
  final DateTime createdAt;
}

/// How far a member has paid what they owe.
enum PayState { unpaid, partial, paid }

/// One member's position on one contribution: what is due and what has been
/// allocated to it from their payments.
class ContributionBalance {
  const ContributionBalance({
    required this.assignmentId,
    required this.contributionId,
    required this.choirId,
    required this.memberId,
    required this.kind,
    required this.title,
    this.periodStart,
    this.dueDate,
    required this.currency,
    required this.active,
    required this.due,
    required this.paid,
  });

  factory ContributionBalance.fromJson(Map<String, dynamic> json) =>
      ContributionBalance(
        assignmentId: (json['assignment_id'] ?? '') as String,
        contributionId: (json['contribution_id'] ?? '') as String,
        choirId: (json['choir_id'] ?? '') as String,
        memberId: (json['member_id'] ?? '') as String,
        kind: contributionKindFrom(json['kind'] as String?),
        title: (json['title'] ?? '') as String,
        periodStart: DateTime.tryParse('${json['period_start'] ?? ''}'),
        dueDate: DateTime.tryParse('${json['due_date'] ?? ''}'),
        currency: (json['currency'] ?? 'TZS') as String,
        active: (json['contribution_status'] ?? 'active') == 'active',
        due: ((json['due'] ?? 0) as num).toDouble(),
        paid: ((json['paid'] ?? 0) as num).toDouble(),
      );

  final String assignmentId;
  final String contributionId;
  final String choirId;
  final String memberId;
  final ContributionKind kind;
  final String title;
  final DateTime? periodStart;
  final DateTime? dueDate;
  final String currency;
  final bool active;
  final double due;
  final double paid;

  double get outstanding => due > paid ? due - paid : 0;

  PayState get state => paid <= 0
      ? PayState.unpaid
      : (paid >= due ? PayState.paid : PayState.partial);

  /// Past its deadline and not fully paid.
  bool isOverdue(DateTime now) =>
      state != PayState.paid &&
      dueDate != null &&
      dueDate!.isBefore(DateTime(now.year, now.month, now.day));
}
