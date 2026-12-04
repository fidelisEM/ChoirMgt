import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/activity_model.dart';
import '../models/treasurer_report_model.dart';
import '../utils/contribution_summary.dart';
import '../utils/dashboard_access.dart';
import '../utils/dashboard_figures.dart';
import '../utils/member_summaries.dart';
import '../utils/paged_query.dart';
import '../utils/voice_part.dart';
import 'treasurer_report_service.dart';

export '../utils/dashboard_figures.dart';

/// A choir to load figures for, and how much of it the person may see.
class ChoirScope {
  const ChoirScope(this.id, this.access);

  final String id;
  final ChoirAccess access;
}

/// What a treasurer report says about money, in the shape the dashboard
/// shows it.
class DashboardTreasury {
  const DashboardTreasury({
    required this.thisMonth,
    required this.months,
    required this.obligations,
  });

  final Map<String, double> thisMonth;
  final List<MonthMoney> months;
  final Map<String, ContributionTotals> obligations;
}

/// Loads the dashboard's figures straight from the database, every choir and
/// every query at the same time. It reads only what the person may see, and
/// a figure that cannot be read is unavailable, never a guess. Money comes
/// from the same treasurer report as the Treasurer's own screens, so the two
/// always agree. It does not touch the controllers the other screens share.
class DashboardService {
  SupabaseClient get _supabase => Supabase.instance.client;

  /// How many weeks of attendance and months of payments the trends cover.
  static const trendWeeks = 6;
  static const trendMonths = 6;

  /// The days the attendance and new-member figures cover.
  static const attendanceDays = 30;

  Future<DashboardFigures> load(
    List<ChoirScope> scopes, {
    DateTime? now,
    int eventLimit = 5,
  }) async {
    final at = now ?? DateTime.now();
    final each = await Future.wait([
      for (final s in scopes) _choir(s, at, eventLimit),
    ]);
    return DashboardFigures.combine(each, eventLimit: eventLimit);
  }

  Future<ChoirFigures> _choir(ChoirScope scope, DateTime now, int limit) async {
    final id = scope.id;
    final access = scope.access;

    /// Runs one read, only when allowed; null means it failed or was skipped.
    Future<T?> guarded<T>(
      bool allowed,
      String what,
      Future<T> Function() run,
    ) async {
      if (!allowed) return null;
      try {
        return await run();
      } catch (e) {
        debugPrint('Dashboard: $what of $id: $e');
        return null;
      }
    }

    Figure<T> of<T>(bool allowed, T? value) => !allowed
        ? Figure<T>.hidden()
        : value == null
        ? Figure<T>.unavailable()
        : Figure<T>.value(value);

    final results = await Future.wait<Object?>([
      guarded<MemberFigures>(
        access.members,
        'members',
        () => _members(id, now),
      ),
      guarded<int>(access.requests, 'requests', () => _pendingRequests(id)),
      guarded<AttendanceFigures>(
        access.attendance,
        'attendance',
        () => _attendance(id, now),
      ),
      guarded<DashboardTreasury>(
        access.finance,
        'money',
        () => _money(id, now),
      ),
      guarded<List<PaymentBrief>>(
        access.finance,
        'payments',
        () => _recentPayments(id),
      ),
      guarded<List<EventBrief>>(
        access.events,
        'events',
        () => _events(id, now),
      ),
      guarded<List<ActivityModel>>(
        access.any,
        'activity',
        () => _activities(id, access),
      ),
    ]);

    final money = results[3] as DashboardTreasury?;
    final events = results[5] as List<EventBrief>?;
    final upcoming = events?.where((e) => _isUpcoming(e, now)).toList();
    final activities = results[6] as List<ActivityModel>?;
    return ChoirFigures(
      members: of(access.members, results[0] as MemberFigures?),
      pendingRequests: of(access.requests, results[1] as int?),
      attendance: of(access.attendance, results[2] as AttendanceFigures?),
      received: of(access.finance, money?.thisMonth),
      trend: of(access.finance, money?.months),
      obligations: of(access.finance, money?.obligations),
      recentPayments: of(access.finance, results[4] as List<PaymentBrief>?),
      upcomingEvents: of(access.events, upcoming?.length),
      nextEvents: of(
        access.events,
        upcoming == null ? null : upcoming.take(limit).toList(),
      ),
      activities: activities ?? const [],
      activitiesFailed: access.any && activities == null,
    );
  }

  /// Registered, active and new members, and who sings what. A deleted or
  /// removed person is not active, so is not counted as a member now.
  Future<MemberFigures> _members(String choirId, DateTime now) async {
    final rows = await fetchAllRows(
      (from, to) => _supabase
          .from('choir_members')
          .select('id, status, join_date, metadata')
          .eq('choir_id', choirId)
          .order('id')
          .range(from, to),
    );
    return membersFromRows(rows, now);
  }

  @visibleForTesting
  static MemberFigures membersFromRows(
    List<Map<String, dynamic>> rows,
    DateTime now,
  ) {
    final since = now.subtract(const Duration(days: attendanceDays));
    var active = 0, fresh = 0;
    final voices = <String, int>{};
    for (final r in rows) {
      if ('${r['status'] ?? 'active'}' != 'active') continue;
      active++;
      final joined = DateTime.tryParse('${r['join_date'] ?? ''}');
      if (joined != null && joined.isAfter(since)) fresh++;
      final voice = voicePartFromMetadata(r['metadata']) ?? '';
      voices[voice] = (voices[voice] ?? 0) + 1;
    }
    return MemberFigures(
      total: rows.length,
      active: active,
      newMembers: fresh,
      voices: voices,
    );
  }

  Future<int> _pendingRequests(String choirId) async {
    final rows = await _supabase
        .from('choir_join_requests')
        .select('id')
        .eq('choir_id', choirId)
        .eq('status', 'pending');
    return rows.length;
  }

  /// The last [attendanceDays] days by what was recorded, the last
  /// [trendWeeks] weeks one by one, and the latest sessions. Only these days
  /// are read, not the choir's whole history.
  Future<AttendanceFigures> _attendance(String choirId, DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    final from = today.subtract(const Duration(days: trendWeeks * 7 - 1));
    final rows = await fetchAllRows(
      (a, b) => _supabase
          .from('attendance_records')
          .select(
            'status, session_id, attendance_sessions!attendance_records_session_id_fkey!inner(title, date, choir_id)',
          )
          .eq('attendance_sessions.choir_id', choirId)
          .gte('attendance_sessions.date', _day(from))
          .lte('attendance_sessions.date', _day(today))
          .order('id')
          .range(a, b),
    );
    return attendanceFromRows(rows, today);
  }

  /// Counts [rows] (a status, a session and its date each) into the last
  /// [attendanceDays] days, [trendWeeks] weeks and the latest sessions,
  /// ending [today]. Excused is its own count: it is not an absence.
  @visibleForTesting
  static AttendanceFigures attendanceFromRows(
    List<Map<String, dynamic>> rows,
    DateTime today,
  ) {
    var present = 0, late = 0, absent = 0, excused = 0;
    final records = List.filled(trendWeeks, 0);
    final attended = List.filled(trendWeeks, 0);
    final sessions = <String, List<Object>>{}; // id: [title, date, counts...]
    final counts = <String, List<int>>{};
    for (final row in rows) {
      final session = row['attendance_sessions'];
      final date = DateTime.tryParse(
        session is Map ? '${session['date'] ?? ''}' : '',
      );
      if (date == null) continue;
      final day = DateTime(date.year, date.month, date.day);
      final daysAgo = today.difference(day).inDays;
      if (daysAgo < 0) continue; // a session still to come
      final status = '${row['status']}';
      if (daysAgo < attendanceDays) {
        switch (status) {
          case 'present':
            present++;
          case 'late':
            late++;
          case 'excused':
            excused++;
          default:
            absent++;
        }
      }
      final week = daysAgo ~/ 7;
      if (week < trendWeeks) {
        final slot = trendWeeks - 1 - week; // oldest first
        records[slot]++;
        if (status == 'present' || status == 'late') attended[slot]++;
      }
      final key = '${row['session_id']}';
      sessions.putIfAbsent(
        key,
        () => [session is Map ? '${session['title'] ?? ''}' : '', day],
      );
      final c = counts.putIfAbsent(key, () => [0, 0, 0, 0]);
      switch (status) {
        case 'present':
          c[0]++;
        case 'late':
          c[1]++;
        case 'excused':
          c[3]++;
        default:
          c[2]++;
      }
    }
    final recent = [
      for (final e in sessions.entries)
        SessionFigure(
          title: e.value[0] as String,
          date: e.value[1] as DateTime,
          present: counts[e.key]![0],
          late: counts[e.key]![1],
          absent: counts[e.key]![2],
          excused: counts[e.key]![3],
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return AttendanceFigures(
      present: present,
      late: late,
      absent: absent,
      excused: excused,
      weeks: [
        for (var i = 0; i < trendWeeks; i++)
          WeekFigure(records: records[i], attended: attended[i]),
      ],
      recent: recent.take(5).toList(),
    );
  }

  /// This month's money, the last months, and what is still owed, all from the
  /// treasurer report for the last [trendMonths] months: the same figures the
  /// Treasurer's own screens show.
  Future<DashboardTreasury> _money(String choirId, DateTime now) async {
    final first = DateTime(now.year, now.month - (trendMonths - 1), 1);
    final result = await TreasurerReportService().load(
      anchorChoir: choirId,
      level: 'choir',
      from: first,
      to: now,
    );
    final report = result.report;
    if (report == null) throw StateError(result.error ?? 'no report');
    return treasuryFromReport(report, now);
  }

  @visibleForTesting
  static DashboardTreasury treasuryFromReport(
    TreasurerReport report,
    DateTime now,
  ) {
    final months = [
      for (var i = trendMonths - 1; i >= 0; i--)
        DateTime(now.year, now.month - i, 1),
    ];
    String key(DateTime m) =>
        '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';
    final byMonth = {for (final m in months) key(m): <String, double>{}};
    for (final line in report.memberByMonth) {
      final bucket = byMonth[line.label];
      if (bucket == null) continue;
      bucket[line.currency] = (bucket[line.currency] ?? 0) + line.amount;
    }
    // Due and paid on every active contribution, member and choir alike, as
    // the treasurer's snapshot adds them up.
    final obligations = <String, ContributionTotals>{};
    for (final c in [
      ...report.memberContributions,
      ...report.choirContributions,
    ]) {
      final so = obligations[c.currency] ?? const ContributionTotals();
      obligations[c.currency] = ContributionTotals(
        due: so.due + c.due,
        paid: so.paid + c.paid,
      );
    }
    return DashboardTreasury(
      thisMonth: byMonth[key(months.last)]!,
      months: [for (final m in months) MonthMoney(m, byMonth[key(m)]!)],
      obligations: obligations,
    );
  }

  Future<List<PaymentBrief>> _recentPayments(String choirId) async {
    final rows = await _supabase
        .from('payments')
        .select('amount, currency, payment_date, description')
        .eq('choir_id', choirId)
        .eq('status', 'completed')
        .order('payment_date', ascending: false)
        .limit(5);
    return [
      for (final r in rows)
        PaymentBrief(
          amount: ((r['amount'] ?? 0) as num).toDouble(),
          currency: ((r['currency'] ?? '') as String).isEmpty
              ? 'TZS'
              : r['currency'] as String,
          paidAt:
              DateTime.tryParse('${r['payment_date'] ?? ''}')?.toLocal() ??
              DateTime.now(),
          description: '${r['description'] ?? ''}',
        ),
    ];
  }

  /// Events that are not drafts or cancelled and have not ended, soonest
  /// first. The count and the list come from the same read.
  Future<List<EventBrief>> _events(String choirId, DateTime now) async {
    final rows = await _supabase
        .from('events')
        .select('*, event_categories(id, key, name, color)')
        .eq('choir_id', choirId)
        .neq('status', 'draft')
        .neq('status', 'cancelled')
        .gte(
          'starts_at',
          now.subtract(const Duration(days: 7)).toUtc().toIso8601String(),
        )
        .order('starts_at')
        .order('id');
    return [
      for (final r in rows)
        EventBrief(
          id: '${r['id']}',
          choirId: choirId,
          title: '${r['title'] ?? ''}',
          startsAt: DateTime.parse(r['starts_at'] as String).toLocal(),
          venue: '${r['venue'] ?? ''}',
          row: Map<String, dynamic>.from(r),
        ),
    ];
  }

  static bool _isUpcoming(EventBrief e, DateTime now) {
    final end = e.row['ends_at'] == null
        ? e.startsAt
        : DateTime.parse(e.row['ends_at'] as String).toLocal();
    return end.isAfter(now);
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The whole platform, for the Super Admin: choirs, accounts, what is new
  /// and what is waiting. Each figure is read on its own, so one that fails
  /// shows as unavailable without hiding the rest.
  Future<PlatformFigures> loadPlatform({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final since = at
        .subtract(const Duration(days: attendanceDays))
        .toUtc()
        .toIso8601String();

    Future<Figure<int>> count(String what, Future<int> Function() run) async {
      try {
        return Figure.value(await run());
      } catch (e) {
        debugPrint('Dashboard platform: $what: $e');
        return const Figure.unavailable();
      }
    }

    final parts = await Future.wait([
      count('choirs', () => _supabase.from('choirs').count()),
      count('users', () => _supabase.from('users').count()),
      count(
        'new users',
        () => _supabase.from('users').count().gte('created_at', since),
      ),
      count(
        'new choirs',
        () => _supabase.from('choirs').count().gte('created_at', since),
      ),
      count(
        'waiting choirs',
        () => _supabase
            .from('choir_registration_requests')
            .count()
            .eq('status', 'pending'),
      ),
    ]);
    return PlatformFigures(
      choirs: parts[0],
      users: parts[1],
      newUsers: parts[2],
      newChoirs: parts[3],
      waitingChoirs: parts[4],
    );
  }

  /// The latest messages sent to the whole of each of [choirIds], newest
  /// first, for a member's dashboard.
  Future<Figure<List<AnnouncementBrief>>> announcements(
    List<String> choirIds, {
    int limit = 3,
  }) async {
    if (choirIds.isEmpty) return const Figure.value([]);
    try {
      final rows = await _supabase
          .from('messages')
          .select('subject, created_at, sender_name')
          .inFilter('choir_id', choirIds)
          .eq('type', 'announcement')
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(limit);
      return Figure.value([
        for (final r in rows)
          AnnouncementBrief(
            title: '${r['subject'] ?? ''}',
            sentAt:
                DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal() ??
                DateTime.now(),
            sender: '${r['sender_name'] ?? ''}',
          ),
      ]);
    } catch (e) {
      debugPrint('Dashboard: announcements: $e');
      return const Figure.unavailable();
    }
  }

  /// The latest real happenings in one choir, newest first. See
  /// [_activities] for what counts. The heading of each is a translation key
  /// (dashAct_...).
  Future<List<ActivityModel>> recentActivities(
    String choirId, {
    int limit = 10,
  }) async {
    try {
      final all = await _activities(
        choirId,
        const ChoirAccess(
          members: true,
          requests: true,
          attendance: true,
          finance: true,
          events: true,
        ),
      );
      all.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return all.take(limit).toList();
    } catch (e) {
      debugPrint('Could not load the recent activity of $choirId: $e');
      return [];
    }
  }

  /// The latest real happenings: people who joined or were approved, payments
  /// received, attendance sessions, events, programmes and songs made. Only
  /// the kinds [access] allows are read. The title holds a translation key
  /// (dashAct_...), the description the detail.
  Future<List<ActivityModel>> _activities(
    String choirId,
    ChoirAccess access,
  ) async {
    Future<List<Map<String, dynamic>>> latest(
      bool allowed,
      String table,
      String columns,
      String order, {
      String? status,
    }) async {
      if (!allowed) return const [];
      var query = _supabase.from(table).select(columns).eq('choir_id', choirId);
      if (status != null) query = query.eq('status', status);
      final rows = await query.order(order, ascending: false).limit(5);
      return List<Map<String, dynamic>>.from(rows);
    }

    final parts = await Future.wait([
      latest(
        access.members,
        'choir_members',
        'join_date, users!choir_members_user_id_fkey(full_name)',
        'join_date',
      ),
      latest(
        access.finance,
        'payments',
        'amount, currency, payment_date, status',
        'payment_date',
      ),
      latest(
        access.attendance,
        'attendance_sessions',
        'title, created_at',
        'created_at',
      ),
      latest(
        access.events,
        'events',
        'title, created_at, status',
        'created_at',
      ),
      latest(
        access.events,
        'service_programmes',
        'title, created_at',
        'created_at',
      ),
      latest(
        access.requests,
        'choir_join_requests',
        'reviewed_at, users!choir_join_requests_user_id_fkey(full_name)',
        'reviewed_at',
        status: 'approved',
      ),
      latest(access.events, 'music', 'title, created_at', 'created_at'),
    ]);

    DateTime when(Object? v) =>
        DateTime.tryParse('${v ?? ''}')?.toLocal() ?? DateTime.now();
    ActivityModel make(
      ActivityType type,
      String key,
      String detail,
      Object? at,
      String id,
    ) => ActivityModel(
      id: id,
      choirId: choirId,
      userId: '',
      type: type,
      title: key,
      description: detail,
      timestamp: when(at),
    );
    String person(Map<String, dynamic> r) {
      final user = r['users'];
      return user is Map ? (user['full_name'] ?? '') as String : '';
    }

    final out = <ActivityModel>[];
    for (final r in parts[0]) {
      out.add(
        make(
          ActivityType.memberJoined,
          'dashAct_member_joined',
          person(r),
          r['join_date'],
          'm${out.length}',
        ),
      );
    }
    for (final r in parts[1]) {
      if (r['status'] != 'completed') continue;
      final currency = ((r['currency'] ?? '') as String).isEmpty
          ? 'TZS'
          : r['currency'] as String;
      out.add(
        make(
          ActivityType.paymentReceived,
          'dashAct_payment',
          formatMoney(((r['amount'] ?? 0) as num).toDouble(), currency),
          r['payment_date'],
          'p${out.length}',
        ),
      );
    }
    for (final r in parts[2]) {
      out.add(
        make(
          ActivityType.attendanceRecorded,
          'dashAct_attendance',
          (r['title'] ?? '') as String,
          r['created_at'],
          'a${out.length}',
        ),
      );
    }
    for (final r in parts[3]) {
      if (r['status'] == 'draft') continue;
      out.add(
        make(
          ActivityType.eventCreated,
          'dashAct_event',
          (r['title'] ?? '') as String,
          r['created_at'],
          'e${out.length}',
        ),
      );
    }
    for (final r in parts[4]) {
      out.add(
        make(
          ActivityType.eventCreated,
          'dashAct_programme',
          (r['title'] ?? '') as String,
          r['created_at'],
          'g${out.length}',
        ),
      );
    }
    for (final r in parts[5]) {
      if (r['reviewed_at'] == null) continue;
      out.add(
        make(
          ActivityType.joinApproved,
          'dashAct_join_approved',
          person(r),
          r['reviewed_at'],
          'j${out.length}',
        ),
      );
    }
    for (final r in parts[6]) {
      out.add(
        make(
          ActivityType.songAdded,
          'dashAct_song',
          (r['title'] ?? '') as String,
          r['created_at'],
          's${out.length}',
        ),
      );
    }
    return out;
  }
}
