import '../models/activity_model.dart';
import 'contribution_summary.dart';

/// One dashboard figure. It is in one of three states, which must never be
/// confused: a [value] (zero included), unavailable (it could not be read, so
/// the screen shows a dash) or hidden (this person may not see it, so the
/// screen shows nothing at all).
class Figure<T> {
  const Figure.value(T this.value) : visible = true;
  const Figure.unavailable() : value = null, visible = true;
  const Figure.hidden() : value = null, visible = false;

  final T? value;
  final bool visible;

  bool get unavailable => visible && value == null;
  bool get hasValue => value != null;

  /// Joins the figures of several choirs. Hidden choirs are left out; if
  /// nobody may see it the result is hidden; if any choir that may be seen
  /// could not be read the total is unavailable, because a partial total
  /// would pass for the whole.
  static Figure<R> join<T, R>(
    Iterable<Figure<T>> parts,
    R Function(List<T> values) add,
  ) {
    final shown = parts.where((p) => p.visible).toList();
    if (shown.isEmpty) return Figure<R>.hidden();
    if (shown.any((p) => p.unavailable)) return Figure<R>.unavailable();
    return Figure<R>.value(add([for (final p in shown) p.value as T]));
  }
}

/// Who is in a choir: everyone ever registered, those active now, those not,
/// the newest, and the sections they sing in.
class MemberFigures {
  const MemberFigures({
    this.total = 0,
    this.active = 0,
    this.newMembers = 0,
    this.voices = const {},
  });

  /// Everyone registered in the choir, active or not.
  final int total;
  final int active;

  /// Active members who joined in the last 30 days.
  final int newMembers;

  /// Active members by voice part. The key '' is members whose voice part has
  /// not been recorded: shown as "not set", never guessed.
  final Map<String, int> voices;

  int get inactive => total - active;

  MemberFigures plus(MemberFigures o) {
    final merged = {...voices};
    o.voices.forEach((k, v) => merged[k] = (merged[k] ?? 0) + v);
    return MemberFigures(
      total: total + o.total,
      active: active + o.active,
      newMembers: newMembers + o.newMembers,
      voices: merged,
    );
  }
}

/// A completed payment, for the list of the latest.
class PaymentBrief {
  const PaymentBrief({
    required this.amount,
    required this.currency,
    required this.paidAt,
    this.description = '',
  });

  final double amount;
  final String currency;
  final DateTime paidAt;
  final String description;
}

/// One attendance session and what was recorded at it.
class SessionFigure {
  const SessionFigure({
    required this.title,
    required this.date,
    this.present = 0,
    this.late = 0,
    this.absent = 0,
    this.excused = 0,
  });

  final String title;
  final DateTime date;
  final int present;
  final int late;
  final int absent;
  final int excused;

  int get total => present + late + absent + excused;
  double? get rate => total == 0 ? null : (present + late) / total * 100;
}

/// A message sent to the whole choir.
class AnnouncementBrief {
  const AnnouncementBrief({
    required this.title,
    required this.sentAt,
    this.sender = '',
  });

  final String title;
  final DateTime sentAt;
  final String sender;
}

/// The platform as a whole, for the Super Admin.
class PlatformFigures {
  const PlatformFigures({
    this.choirs = const Figure.unavailable(),
    this.users = const Figure.unavailable(),
    this.newUsers = const Figure.unavailable(),
    this.newChoirs = const Figure.unavailable(),
    this.waitingChoirs = const Figure.unavailable(),
  });

  final Figure<int> choirs;
  final Figure<int> users;

  /// Accounts created in the last 30 days.
  final Figure<int> newUsers;

  /// Choirs registered in the last 30 days.
  final Figure<int> newChoirs;

  /// Requests to register a choir that are waiting for an answer.
  final Figure<int> waitingChoirs;
}

/// Attendance records of one stretch of days, by what was recorded.
class AttendanceFigures {
  const AttendanceFigures({
    this.present = 0,
    this.late = 0,
    this.absent = 0,
    this.excused = 0,
    this.weeks = const [],
    this.recent = const [],
  });

  final int present;
  final int late;
  final int absent;
  final int excused;

  /// The last weeks, oldest first, each with how many records it holds and
  /// how many of them were someone attending.
  final List<WeekFigure> weeks;

  /// The latest sessions with something recorded, newest first.
  final List<SessionFigure> recent;

  int get total => present + late + absent + excused;

  /// Present or late, over every record. Null when nothing was recorded: there
  /// is no rate then, which is not the same as a rate of zero.
  double? get rate => total == 0 ? null : (present + late) / total * 100;

  AttendanceFigures plus(AttendanceFigures other) {
    final count = weeks.length > other.weeks.length
        ? weeks.length
        : other.weeks.length;
    return AttendanceFigures(
      recent: ([
        ...recent,
        ...other.recent,
      ]..sort((a, b) => b.date.compareTo(a.date))).take(5).toList(),
      present: present + other.present,
      late: late + other.late,
      absent: absent + other.absent,
      excused: excused + other.excused,
      weeks: [
        for (var i = 0; i < count; i++)
          WeekFigure(
            records:
                (i < weeks.length ? weeks[i].records : 0) +
                (i < other.weeks.length ? other.weeks[i].records : 0),
            attended:
                (i < weeks.length ? weeks[i].attended : 0) +
                (i < other.weeks.length ? other.weeks[i].attended : 0),
          ),
      ],
    );
  }
}

class WeekFigure {
  const WeekFigure({required this.records, required this.attended});

  final int records;
  final int attended;

  /// Null for a week with no records, not zero.
  double? get rate => records == 0 ? null : attended / records * 100;
}

/// Money received in one month, by currency. Currencies are never added.
class MonthMoney {
  const MonthMoney(this.month, this.byCurrency);

  final DateTime month;
  final Map<String, double> byCurrency;
}

/// An event on the dashboard, as read from the database.
class EventBrief {
  const EventBrief({
    required this.id,
    required this.choirId,
    required this.title,
    required this.startsAt,
    required this.venue,
    required this.row,
  });

  final String id;
  final String choirId;
  final String title;
  final DateTime startsAt;
  final String venue;

  /// The whole record, for opening the event.
  final Map<String, dynamic> row;
}

/// What the dashboard knows about one choir. Each figure is a value, or
/// unavailable, or hidden (see [Figure]).
class ChoirFigures {
  const ChoirFigures({
    this.members = const Figure.hidden(),
    this.pendingRequests = const Figure.hidden(),
    this.attendance = const Figure.hidden(),
    this.received = const Figure.hidden(),
    this.trend = const Figure.hidden(),
    this.obligations = const Figure.hidden(),
    this.recentPayments = const Figure.hidden(),
    this.upcomingEvents = const Figure.hidden(),
    this.nextEvents = const Figure.hidden(),
    this.activities = const [],
    this.activitiesFailed = false,
  });

  final Figure<MemberFigures> members;

  /// Join requests waiting for an answer.
  final Figure<int> pendingRequests;
  final Figure<AttendanceFigures> attendance;

  /// Completed payments this month, by currency.
  final Figure<Map<String, double>> received;

  /// Completed payments for each of the last months, oldest first.
  final Figure<List<MonthMoney>> trend;

  /// Due and paid on active contributions, by currency.
  final Figure<Map<String, ContributionTotals>> obligations;
  final Figure<List<PaymentBrief>> recentPayments;
  final Figure<int> upcomingEvents;
  final Figure<List<EventBrief>> nextEvents;
  final List<ActivityModel> activities;
  final bool activitiesFailed;
}

/// The dashboard's figures for all of someone's choirs together.
class DashboardFigures {
  const DashboardFigures({
    required this.members,
    required this.pendingRequests,
    required this.attendance,
    required this.received,
    required this.trend,
    required this.obligations,
    required this.recentPayments,
    required this.upcomingEvents,
    required this.nextEvents,
    required this.activities,
    required this.activitiesFailed,
  });

  /// Nothing loaded yet and nothing permitted.
  const DashboardFigures.empty()
    : members = const Figure.hidden(),
      pendingRequests = const Figure.hidden(),
      attendance = const Figure.hidden(),
      received = const Figure.hidden(),
      trend = const Figure.hidden(),
      obligations = const Figure.hidden(),
      recentPayments = const Figure.hidden(),
      upcomingEvents = const Figure.hidden(),
      nextEvents = const Figure.hidden(),
      activities = const [],
      activitiesFailed = false;

  final Figure<MemberFigures> members;
  final Figure<int> pendingRequests;
  final Figure<AttendanceFigures> attendance;
  final Figure<Map<String, double>> received;
  final Figure<List<MonthMoney>> trend;
  final Figure<Map<String, ContributionTotals>> obligations;
  final Figure<List<PaymentBrief>> recentPayments;
  final Figure<int> upcomingEvents;
  final Figure<List<EventBrief>> nextEvents;
  final List<ActivityModel> activities;
  final bool activitiesFailed;

  /// Adds the choirs up: members and events as numbers, money per currency
  /// and month, attendance by what was recorded. The newest activities across
  /// all of them are kept, and the soonest events.
  static DashboardFigures combine(
    List<ChoirFigures> choirs, {
    int activityLimit = 10,
    int eventLimit = 5,
  }) {
    final activities = [for (final c in choirs) ...c.activities]
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return DashboardFigures(
      members: Figure.join<MemberFigures, MemberFigures>(
        choirs.map((c) => c.members),
        (v) => v.fold(const MemberFigures(), (a, b) => a.plus(b)),
      ),
      pendingRequests: Figure.join<int, int>(
        choirs.map((c) => c.pendingRequests),
        (v) => v.fold(0, (a, b) => a + b),
      ),
      recentPayments: Figure.join<List<PaymentBrief>, List<PaymentBrief>>(
        choirs.map((c) => c.recentPayments),
        (v) => ([
          for (final list in v) ...list,
        ]..sort((a, b) => b.paidAt.compareTo(a.paidAt))).take(5).toList(),
      ),
      attendance: Figure.join<AttendanceFigures, AttendanceFigures>(
        choirs.map((c) => c.attendance),
        (v) => v.fold(const AttendanceFigures(), (a, b) => a.plus(b)),
      ),
      received: Figure.join<Map<String, double>, Map<String, double>>(
        choirs.map((c) => c.received),
        _addMoney,
      ),
      trend: Figure.join<List<MonthMoney>, List<MonthMoney>>(
        choirs.map((c) => c.trend),
        _addTrends,
      ),
      obligations:
          Figure.join<
            Map<String, ContributionTotals>,
            Map<String, ContributionTotals>
          >(choirs.map((c) => c.obligations), (v) {
            final out = <String, ContributionTotals>{};
            for (final m in v) {
              m.forEach((currency, t) {
                final so = out[currency] ?? const ContributionTotals();
                out[currency] = ContributionTotals(
                  due: so.due + t.due,
                  paid: so.paid + t.paid,
                );
              });
            }
            return out;
          }),
      upcomingEvents: Figure.join<int, int>(
        choirs.map((c) => c.upcomingEvents),
        (v) => v.fold(0, (a, b) => a + b),
      ),
      nextEvents: Figure.join<List<EventBrief>, List<EventBrief>>(
        choirs.map((c) => c.nextEvents),
        (v) =>
            ([for (final list in v) ...list]
                  ..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
                .take(eventLimit)
                .toList(),
      ),
      activities: activities.take(activityLimit).toList(),
      activitiesFailed: choirs.any((c) => c.activitiesFailed),
    );
  }

  static Map<String, double> _addMoney(List<Map<String, double>> parts) {
    final out = <String, double>{};
    for (final m in parts) {
      m.forEach((currency, amount) {
        out[currency] = (out[currency] ?? 0) + amount;
      });
    }
    return out;
  }

  static List<MonthMoney> _addTrends(List<List<MonthMoney>> parts) {
    final byMonth = <DateTime, Map<String, double>>{};
    for (final list in parts) {
      for (final m in list) {
        byMonth[m.month] = _addMoney([byMonth[m.month] ?? {}, m.byCurrency]);
      }
    }
    final months = byMonth.keys.toList()..sort();
    return [for (final m in months) MonthMoney(m, byMonth[m]!)];
  }
}
