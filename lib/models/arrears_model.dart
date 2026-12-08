double _n(Object? v) => ((v ?? 0) as num).toDouble();

/// How late someone is, counted from the oldest contribution they have not
/// fully paid that is past its due date.
enum ArrearsBucket {
  current('current'),
  d1to30('d1_30'),
  d31to90('d31_90'),
  d91plus('d91');

  const ArrearsBucket(this.code);

  final String code;

  static ArrearsBucket from(String code) => ArrearsBucket.values.firstWhere(
    (b) => b.code == code,
    orElse: () => ArrearsBucket.current,
  );

  /// Whether a reminder makes sense: something is actually late.
  bool get isLate => this != ArrearsBucket.current;
}

/// How late a payer is whose oldest unpaid due date was [oldestDue] on
/// [asOf]; mirrors the database so the screen and the reminders agree.
ArrearsBucket bucketFor(DateTime? oldestDue, DateTime asOf) {
  if (oldestDue == null) return ArrearsBucket.current;
  final due = DateTime(oldestDue.year, oldestDue.month, oldestDue.day);
  final today = DateTime(asOf.year, asOf.month, asOf.day);
  final days = today.difference(due).inDays;
  if (days <= 0) return ArrearsBucket.current;
  if (days <= 30) return ArrearsBucket.d1to30;
  if (days <= 90) return ArrearsBucket.d31to90;
  return ArrearsBucket.d91plus;
}

class ArrearsTotals {
  const ArrearsTotals({
    required this.bucket,
    required this.members,
    required this.memberAmount,
    required this.choirs,
    required this.choirAmount,
  });

  factory ArrearsTotals.fromJson(Map<String, dynamic> j) => ArrearsTotals(
    bucket: ArrearsBucket.from('${j['bucket']}'),
    members: _n(j['members']).toInt(),
    memberAmount: _n(j['member_amount']),
    choirs: _n(j['choirs']).toInt(),
    choirAmount: _n(j['choir_amount']),
  );

  final ArrearsBucket bucket;
  final int members;
  final double memberAmount;
  final int choirs;
  final double choirAmount;

  int get people => members + choirs;
  double get amount => memberAmount + choirAmount;
}

/// One member or choir that owes.
class ArrearsLine {
  const ArrearsLine({
    required this.name,
    required this.choir,
    required this.isChoir,
    required this.owed,
    required this.contributions,
    required this.oldestDue,
    required this.daysLate,
    required this.bucket,
    required this.reachable,
  });

  factory ArrearsLine.member(Map<String, dynamic> j) => ArrearsLine(
    name: '${j['name'] ?? ''}',
    choir: '${j['choir'] ?? ''}',
    isChoir: false,
    owed: _n(j['owed']),
    contributions: _n(j['contributions']).toInt(),
    oldestDue: DateTime.tryParse('${j['oldest_due'] ?? ''}'),
    daysLate: _n(j['days_late']).toInt(),
    bucket: ArrearsBucket.from('${j['bucket']}'),
    reachable: j['reachable'] != false,
  );

  factory ArrearsLine.choir(Map<String, dynamic> j) => ArrearsLine(
    name: '${j['name'] ?? ''}',
    choir: '',
    isChoir: true,
    owed: _n(j['owed']),
    contributions: _n(j['contributions']).toInt(),
    oldestDue: DateTime.tryParse('${j['oldest_due'] ?? ''}'),
    daysLate: _n(j['days_late']).toInt(),
    bucket: ArrearsBucket.from('${j['bucket']}'),
    reachable: true,
  );

  final String name;
  final String choir;
  final bool isChoir;
  final double owed;
  final int contributions;
  final DateTime? oldestDue;
  final int daysLate;
  final ArrearsBucket bucket;

  /// Has an account, so an in-app reminder can reach them.
  final bool reachable;
}

class ArrearsReport {
  const ArrearsReport({
    required this.currency,
    required this.asOf,
    required this.totals,
    required this.members,
    required this.choirs,
  });

  factory ArrearsReport.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) => [
      for (final r in (j[k] as List? ?? const []))
        Map<String, dynamic>.from(r as Map),
    ];
    return ArrearsReport(
      currency: '${j['currency']}',
      asOf: DateTime.parse('${j['as_of']}'),
      totals: list('buckets').map(ArrearsTotals.fromJson).toList(),
      members: list('members').map(ArrearsLine.member).toList(),
      choirs: list('choirs').map(ArrearsLine.choir).toList(),
    );
  }

  final String currency;
  final DateTime asOf;
  final List<ArrearsTotals> totals;
  final List<ArrearsLine> members;
  final List<ArrearsLine> choirs;

  ArrearsTotals totalFor(ArrearsBucket b) => totals.firstWhere(
    (t) => t.bucket == b,
    orElse: () => ArrearsTotals(
      bucket: b,
      members: 0,
      memberAmount: 0,
      choirs: 0,
      choirAmount: 0,
    ),
  );

  List<ArrearsLine> inBucket(ArrearsBucket b) => [
    ...choirs.where((c) => c.bucket == b),
    ...members.where((m) => m.bucket == b),
  ];

  double get totalOwed => totals.fold(0, (s, t) => s + t.amount);
  int get totalPeople => totals.fold(0, (s, t) => s + t.people);
}

/// What sending reminders to a group did.
class ReminderOutcome {
  const ReminderOutcome({
    required this.sent,
    required this.skipped,
    required this.unreachable,
  });

  factory ReminderOutcome.fromJson(Map<String, dynamic> j) => ReminderOutcome(
    sent: _n(j['sent']).toInt(),
    skipped: _n(j['skipped']).toInt(),
    unreachable: _n(j['unreachable']).toInt(),
  );

  final int sent;
  final int skipped;
  final int unreachable;
}
