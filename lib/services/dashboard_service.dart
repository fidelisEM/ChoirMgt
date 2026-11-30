import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/paged_query.dart';
import '../models/activity_model.dart';
import '../utils/member_summaries.dart';
import 'attendance_service.dart';

/// What the dashboard knows about one choir. A null means that figure could
/// not be read; it is left out of the totals rather than guessed.
class ChoirFigures {
  const ChoirFigures({
    this.members,
    this.recentAttendance,
    this.received = const {},
    this.upcomingEvents,
    this.activities = const [],
    this.failed = false,
  });

  final int? members;

  /// The present-rate over the last 30 days, or null when the choir has no
  /// sessions to measure.
  final double? recentAttendance;

  /// Completed payments this month, by currency.
  final Map<String, double> received;
  final int? upcomingEvents;
  final List<ActivityModel> activities;

  /// Something could not be loaded for this choir.
  final bool failed;
}

/// The dashboard's numbers for all of someone's choirs together.
class DashboardFigures {
  const DashboardFigures({
    required this.members,
    required this.attendancePercent,
    required this.received,
    required this.upcomingEvents,
    required this.incompleteChoirs,
    required this.activities,
  });

  final int members;

  /// The mean over choirs that have sessions; null when none do.
  final double? attendancePercent;
  final Map<String, double> received;
  final int upcomingEvents;
  final int incompleteChoirs;
  final List<ActivityModel> activities;

  /// Adds the choirs up. Choirs with no attendance rate are left out of the
  /// mean, and the ten newest activities across all of them are kept.
  static DashboardFigures combine(List<ChoirFigures> choirs) {
    var members = 0;
    var upcoming = 0;
    var failed = 0;
    var rateSum = 0.0;
    var rated = 0;
    final received = <String, double>{};
    final activities = <ActivityModel>[];

    for (final c in choirs) {
      members += c.members ?? 0;
      upcoming += c.upcomingEvents ?? 0;
      if (c.failed) failed++;
      if (c.recentAttendance != null) {
        rateSum += c.recentAttendance!;
        rated++;
      }
      c.received.forEach((currency, amount) {
        received[currency] = (received[currency] ?? 0) + amount;
      });
      activities.addAll(c.activities);
    }

    activities.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return DashboardFigures(
      members: members,
      attendancePercent: rated == 0 ? null : rateSum / rated,
      received: received,
      upcomingEvents: upcoming,
      incompleteChoirs: failed,
      activities: activities.take(10).toList(),
    );
  }
}

/// Loads the dashboard's figures straight from the database, every choir and
/// every query at the same time. It does not touch the controllers the other
/// screens share, so opening the dashboard no longer replaces what they hold.
class DashboardService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<DashboardFigures> load(List<String> choirIds, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    final each = await Future.wait([for (final id in choirIds) _choir(id, at)]);
    return DashboardFigures.combine(each);
  }

  Future<ChoirFigures> _choir(String choirId, DateTime now) async {
    var failed = false;

    Future<T?> guarded<T>(String what, Future<T> Function() run) async {
      try {
        return await run();
      } catch (e) {
        failed = true;
        debugPrint('Dashboard: $what of $choirId: $e');
        return null;
      }
    }

    final results = await Future.wait<Object?>([
      guarded<int>('members', () => _members(choirId)),
      guarded<double?>('attendance', () => _attendance(choirId)),
      guarded<Map<String, double>>('payments', () => _received(choirId, now)),
      guarded<int>('events', () => _upcomingEvents(choirId, now)),
      guarded<List<ActivityModel>>('activity', () => _activities(choirId)),
    ]);

    return ChoirFigures(
      members: results[0] as int?,
      recentAttendance: results[1] as double?,
      received: (results[2] as Map<String, double>?) ?? const {},
      upcomingEvents: results[3] as int?,
      activities: (results[4] as List<ActivityModel>?) ?? const [],
      failed: failed,
    );
  }

  Future<int> _members(String choirId) async {
    final rows = await _supabase
        .from('choir_members')
        .select('id')
        .eq('choir_id', choirId);
    return rows.length;
  }

  Future<double?> _attendance(String choirId) async {
    final stats = await AttendanceService().getAttendanceStats(choirId);
    return (stats['total_sessions'] ?? 0) > 0
        ? stats['recent_percentage']
        : null;
  }

  Future<Map<String, double>> _received(String choirId, DateTime now) async {
    final monthStart = DateTime(now.year, now.month, 1);
    final rows = await fetchAllRows(
      (from, to) => _supabase
          .from('payments')
          .select('id, amount, currency')
          .eq('choir_id', choirId)
          .eq('status', 'completed')
          .gte('payment_date', monthStart.toIso8601String())
          .lte('payment_date', now.toIso8601String())
          .order('id')
          .range(from, to),
    );
    final byCurrency = <String, double>{};
    for (final r in rows) {
      final currency = ((r['currency'] ?? '') as String).isEmpty
          ? 'TZS'
          : r['currency'] as String;
      byCurrency[currency] =
          (byCurrency[currency] ?? 0) + ((r['amount'] ?? 0) as num).toDouble();
    }
    return byCurrency;
  }

  Future<int> _upcomingEvents(String choirId, DateTime now) async {
    final rows = await _supabase
        .from('events')
        .select('status, starts_at, ends_at')
        .eq('choir_id', choirId)
        .neq('status', 'draft')
        .neq('status', 'cancelled')
        .gte(
          'starts_at',
          now.subtract(const Duration(days: 7)).toUtc().toIso8601String(),
        );
    return rows.where((r) {
      final start = DateTime.parse(r['starts_at'] as String);
      final end = r['ends_at'] == null
          ? start
          : DateTime.parse(r['ends_at'] as String);
      return end.isAfter(now);
    }).length;
  }

  /// The latest real happenings in one choir, newest first. See
  /// [_activities] for what counts. The heading of each is a translation key
  /// (dashAct_...).
  Future<List<ActivityModel>> recentActivities(
    String choirId, {
    int limit = 10,
  }) async {
    try {
      final all = await _activities(choirId);
      all.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return all.take(limit).toList();
    } catch (e) {
      debugPrint('Could not load the recent activity of $choirId: $e');
      return [];
    }
  }

  /// The latest real happenings: people who joined, payments received,
  /// attendance sessions, events and programmes made. The title holds a
  /// translation key (dashAct_...), the description the detail.
  Future<List<ActivityModel>> _activities(String choirId) async {
    Future<List<Map<String, dynamic>>> latest(
      String table,
      String columns,
      String order,
    ) async {
      final rows = await _supabase
          .from(table)
          .select(columns)
          .eq('choir_id', choirId)
          .order(order, ascending: false)
          .limit(5);
      return List<Map<String, dynamic>>.from(rows);
    }

    final parts = await Future.wait([
      latest(
        'choir_members',
        'join_date, users!choir_members_user_id_fkey(full_name)',
        'join_date',
      ),
      latest(
        'payments',
        'amount, currency, payment_date, status',
        'payment_date',
      ),
      latest('attendance_sessions', 'title, created_at', 'created_at'),
      latest('events', 'title, created_at, status', 'created_at'),
      latest('service_programmes', 'title, created_at', 'created_at'),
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

    final out = <ActivityModel>[];
    for (final r in parts[0]) {
      final user = r['users'];
      final name = user is Map ? (user['full_name'] ?? '') as String : '';
      out.add(
        make(
          ActivityType.memberJoined,
          'dashAct_member_joined',
          name,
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
    return out;
  }
}
