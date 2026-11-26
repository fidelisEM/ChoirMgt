double _n(Object? v) => ((v ?? 0) as num).toDouble();

/// Money received in a currency, and how much of it counted towards
/// contributions.
class ReceivedLine {
  const ReceivedLine({
    required this.currency,
    required this.received,
    required this.payments,
    required this.counted,
  });

  factory ReceivedLine.fromJson(Map<String, dynamic> j) => ReceivedLine(
    currency: '${j['currency']}',
    received: _n(j['received']),
    payments: _n(j['payments']).toInt(),
    counted: _n(j['counted']),
  );

  final String currency;
  final double received;
  final int payments;

  /// Counted towards contributions; the rest was not allocated to anything.
  final double counted;

  double get notCounted => received > counted ? received - counted : 0;
}

/// An amount grouped by something (a method, a month, a choir) in a currency.
class AmountLine {
  const AmountLine({
    required this.label,
    required this.currency,
    required this.amount,
    required this.payments,
  });

  final String label;
  final String currency;
  final double amount;
  final int payments;
}

/// One contribution: how much is due, how much has been paid, and how many
/// have not paid it all.
class ContributionLine {
  const ContributionLine({
    required this.title,
    required this.kind,
    required this.scopeLevel,
    required this.dueDate,
    required this.currency,
    required this.parties,
    required this.unpaid,
    required this.due,
    required this.paid,
  });

  factory ContributionLine.fromJson(Map<String, dynamic> j) => ContributionLine(
    title: '${j['title']}',
    kind: '${j['kind']}',
    scopeLevel: '${j['scope_level']}',
    dueDate: DateTime.tryParse('${j['due_date'] ?? ''}'),
    currency: '${j['currency']}',
    parties: _n(j['parties']).toInt(),
    unpaid: _n(j['unpaid']).toInt(),
    due: _n(j['due']),
    paid: _n(j['paid']),
  );

  final String title;
  final String kind;
  final String scopeLevel;
  final DateTime? dueDate;
  final String currency;
  final int parties;
  final int unpaid;
  final double due;
  final double paid;

  double get outstanding => due > paid ? due - paid : 0;
  double get share => due <= 0 ? 0 : (paid / due).clamp(0, 1).toDouble();
}

/// Someone (a member or a choir) who still owes, and how much.
class OwingLine {
  const OwingLine({
    required this.name,
    required this.choir,
    required this.currency,
    required this.outstanding,
  });

  final String name;
  final String choir;
  final String currency;
  final double outstanding;
}

/// The treasurer's report, as the database gathered it. Member payments and
/// choir payments are kept in separate lists; nothing is added across
/// currencies.
class TreasurerReport {
  const TreasurerReport({
    required this.from,
    required this.to,
    required this.level,
    required this.choirs,
    required this.memberReceived,
    required this.memberByMethod,
    required this.memberByMonth,
    required this.memberByChoir,
    required this.memberReversed,
    required this.choirReceived,
    required this.choirByChoir,
    required this.choirReversed,
    required this.memberContributions,
    required this.choirContributions,
    required this.membersOwing,
    required this.choirsOwing,
    required this.review,
  });

  factory TreasurerReport.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String key) => [
      for (final r in (j[key] as List? ?? const []))
        Map<String, dynamic>.from(r as Map),
    ];
    AmountLine amount(Map<String, dynamic> r, String labelKey) => AmountLine(
      label: '${r[labelKey] ?? ''}',
      currency: '${r['currency']}',
      amount: _n(r['amount']),
      payments: _n(r['payments']).toInt(),
    );
    return TreasurerReport(
      from: DateTime.parse('${j['from']}'),
      to: DateTime.parse('${j['to']}'),
      level: '${j['level']}',
      choirs: _n(j['choirs']).toInt(),
      memberReceived: list(
        'member_received',
      ).map(ReceivedLine.fromJson).toList(),
      memberByMethod: [
        for (final r in list('member_by_method')) amount(r, 'method'),
      ],
      memberByMonth: [
        for (final r in list('member_by_month')) amount(r, 'month'),
      ],
      memberByChoir: [
        for (final r in list('member_by_choir')) amount(r, 'choir'),
      ],
      memberReversed: [
        for (final r in list('member_reversed')) amount(r, 'currency'),
      ],
      choirReceived: list('choir_received').map(ReceivedLine.fromJson).toList(),
      choirByChoir: [
        for (final r in list('choir_by_choir')) amount(r, 'choir'),
      ],
      choirReversed: [
        for (final r in list('choir_reversed')) amount(r, 'currency'),
      ],
      memberContributions: list(
        'member_contributions',
      ).map(ContributionLine.fromJson).toList(),
      choirContributions: list(
        'choir_contributions',
      ).map(ContributionLine.fromJson).toList(),
      membersOwing: [
        for (final r in list('members_owing'))
          OwingLine(
            name: '${r['member']}',
            choir: '${r['choir']}',
            currency: '${r['currency']}',
            outstanding: _n(r['outstanding']),
          ),
      ],
      choirsOwing: [
        for (final r in list('choirs_owing'))
          OwingLine(
            name: '${r['choir']}',
            choir: '',
            currency: '${r['currency']}',
            outstanding: _n(r['outstanding']),
          ),
      ],
      review: [
        for (final r in list('review')) amount({...r, 'label': ''}, 'label'),
      ],
    );
  }

  final DateTime from;
  final DateTime to;
  final String level;
  final int choirs;
  final List<ReceivedLine> memberReceived;
  final List<AmountLine> memberByMethod;
  final List<AmountLine> memberByMonth;
  final List<AmountLine> memberByChoir;
  final List<AmountLine> memberReversed;
  final List<ReceivedLine> choirReceived;
  final List<AmountLine> choirByChoir;
  final List<AmountLine> choirReversed;
  final List<ContributionLine> memberContributions;
  final List<ContributionLine> choirContributions;
  final List<OwingLine> membersOwing;
  final List<OwingLine> choirsOwing;

  /// Payments waiting for review: money counted towards nothing.
  final List<AmountLine> review;

  /// Every currency that appears anywhere in the report.
  List<String> get currencies {
    final set = <String>{
      for (final r in memberReceived) r.currency,
      for (final r in choirReceived) r.currency,
      for (final c in memberContributions) c.currency,
      for (final c in choirContributions) c.currency,
    };
    return set.toList()..sort();
  }
}
