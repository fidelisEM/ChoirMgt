/// What a contribution is for: a month's dues or a special collection.
enum ContributionKind { monthly, special }

/// Who a contribution is asked of: individual members or whole choirs.
enum ContributionTarget { members, choirs }

/// The organisational levels a Treasurer can collect at, narrowest first. The
/// names are the ones stored (a member's level): `national` is the Taifa and
/// `diocese` the Jimbo.
const scopeLevels = ['choir', 'parish', 'decania', 'diocese', 'national'];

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
    this.scopeLevel = 'choir',
    this.target = ContributionTarget.members,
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
    scopeLevel: (json['scope_level'] ?? 'choir') as String,
    target: json['target'] == 'choirs'
        ? ContributionTarget.choirs
        : ContributionTarget.members,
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

  /// The level that collects it: 'choir', 'parish', 'decania', 'diocese' or
  /// 'national'.
  final String scopeLevel;
  final ContributionTarget target;
  final DateTime createdAt;
}

/// How far a member has paid what they owe.
enum PayState { unpaid, partial, paid }

/// What something is owed and what has been paid towards it: shared by a
/// member's obligation and a choir's obligation so the same totals and filters
/// work on both. The two kinds are never added together.
abstract class PayableBalance {
  const PayableBalance();

  ContributionKind get kind;
  String get currency;
  bool get active;
  double get due;
  double get paid;
  DateTime? get dueDate;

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

/// One member's position on one contribution: what is due and what has been
/// allocated to it from their payments.
class ContributionBalance extends PayableBalance {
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
  @override
  final ContributionKind kind;
  final String title;
  final DateTime? periodStart;
  @override
  final DateTime? dueDate;
  @override
  final String currency;
  @override
  final bool active;
  @override
  final double due;
  @override
  final double paid;
}

/// One choir's obligation to a wider unit on one contribution: what the choir
/// owes and what it has paid. Kept apart from the members' obligations.
class ChoirContributionBalance extends PayableBalance {
  ChoirContributionBalance({
    required this.assignmentId,
    required this.contributionId,
    required this.choirId,
    required this.choirName,
    required this.kind,
    required this.title,
    this.dueDate,
    required this.currency,
    required this.active,
    required this.due,
    required this.paid,
  });

  factory ChoirContributionBalance.fromJson(Map<String, dynamic> json) =>
      ChoirContributionBalance(
        assignmentId: (json['assignment_id'] ?? '') as String,
        contributionId: (json['contribution_id'] ?? '') as String,
        choirId: (json['choir_id'] ?? '') as String,
        choirName: (json['choir_name'] ?? '') as String,
        kind: contributionKindFrom(json['kind'] as String?),
        title: (json['title'] ?? '') as String,
        dueDate: DateTime.tryParse('${json['due_date'] ?? ''}'),
        currency: (json['currency'] ?? 'TZS') as String,
        active: (json['contribution_status'] ?? 'active') == 'active',
        due: ((json['due'] ?? 0) as num).toDouble(),
        paid: ((json['paid'] ?? 0) as num).toDouble(),
      );

  final String assignmentId;
  final String contributionId;
  final String choirId;
  final String choirName;
  final String title;
  @override
  final ContributionKind kind;
  @override
  final DateTime? dueDate;
  @override
  final String currency;
  @override
  final bool active;
  @override
  final double due;
  @override
  final double paid;
}
