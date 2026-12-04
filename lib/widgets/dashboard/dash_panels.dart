import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/activity_model.dart';
import '../../utils/app_translations.dart';
import '../../utils/contribution_summary.dart';
import '../../utils/dashboard_figures.dart';
import '../../utils/member_summaries.dart';
import '../../utils/voice_part.dart';
import 'dash_basics.dart';
import 'dash_palette.dart';

/// Money by currency: received this month, collected on contributions and
/// still outstanding, with the last months as bars. Currencies are never
/// added together; each has its own block.
class DashFinancePanel extends StatefulWidget {
  const DashFinancePanel({
    super.key,
    required this.received,
    required this.obligations,
    required this.trend,
    this.recentPayments = const Figure.hidden(),
    this.loading = false,
    this.onRetry,
    this.onOpen,
    this.onOpenReports,
  });

  final Figure<Map<String, double>> received;
  final Figure<Map<String, ContributionTotals>> obligations;
  final Figure<List<MonthMoney>> trend;
  final Figure<List<PaymentBrief>> recentPayments;
  final bool loading;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;

  /// Opens the financial reports; null when this person may not.
  final VoidCallback? onOpenReports;

  @override
  State<DashFinancePanel> createState() => _DashFinancePanelState();
}

class _DashFinancePanelState extends State<DashFinancePanel> {
  String? _chosen;

  List<String> get _currencies {
    final all = <String>{
      ...?widget.received.value?.keys,
      ...?widget.obligations.value?.keys,
      for (final m in widget.trend.value ?? const <MonthMoney>[])
        ...m.byCurrency.keys,
    };
    return all.toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    final allUnavailable =
        widget.received.unavailable &&
        widget.obligations.unavailable &&
        widget.trend.unavailable;
    final currencies = _currencies;
    final currency = currencies.contains(_chosen)
        ? _chosen!
        : (currencies.isEmpty ? null : currencies.first);
    return DashPanel(
      title: context.tr('dashFinance'),
      icon: Icons.account_balance_wallet_rounded,
      period: context.tr('dashPeriodThisMonth'),
      loading: widget.loading,
      unavailable: allUnavailable,
      onRetry: widget.onRetry,
      trailing: widget.onOpen == null
          ? null
          : IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: context.tr('payments'),
              onPressed: widget.onOpen,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            ),
      child:
          currencies.isEmpty &&
              !widget.received.unavailable &&
              !widget.obligations.unavailable
          ? DashMessage(
              icon: Icons.savings_outlined,
              text: context.tr('dashNoMoney'),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (currencies.isEmpty)
                  // Something could not be read and nothing else is known.
                  DashMessage(
                    icon: Icons.cloud_off_rounded,
                    text: context.tr('dashUnavailable'),
                  ),
                for (final c in currencies) ...[
                  _CurrencyBlock(
                    currency: c,
                    received: widget.received,
                    obligations: widget.obligations,
                    showHeading: currencies.length > 1,
                  ),
                  const SizedBox(height: 12),
                ],
                _trend(context, currencies, currency),
                ..._recent(context),
                if (widget.onOpen != null || widget.onOpenReports != null) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (widget.onOpenReports != null)
                        OutlinedButton.icon(
                          onPressed: widget.onOpenReports,
                          icon: const Icon(Icons.analytics_rounded, size: 16),
                          label: Text(context.tr('dashFinReports')),
                        ),
                      if (widget.onOpen != null)
                        OutlinedButton.icon(
                          onPressed: widget.onOpen,
                          icon: const Icon(Icons.payments_rounded, size: 16),
                          label: Text(context.tr('payments')),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }

  List<Widget> _recent(BuildContext context) {
    final list = widget.recentPayments.value;
    if (list == null || list.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      Text(
        context.tr('dashRecentPayments'),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Dash.mute,
        ),
      ),
      for (final pay in list.take(4))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  pay.description.isEmpty
                      ? context.tr('dashPayment')
                      : pay.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: Dash.ink),
                ),
              ),
              Text(
                DateFormat('d MMM').format(pay.paidAt),
                style: const TextStyle(fontSize: 11, color: Dash.mute),
              ),
              const SizedBox(width: 10),
              Text(
                formatMoney(pay.amount, pay.currency),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: Dash.present,
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _trend(BuildContext context, List<String> currencies, String? c) {
    final trend = widget.trend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${context.tr('dashTrend')} · ${context.tr('dashPeriodLast6Months')}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Dash.mute,
          ),
        ),
        if (currencies.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final cur in currencies)
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(cur, style: const TextStyle(fontSize: 11)),
                    selected: cur == c,
                    onSelected: (_) => setState(() => _chosen = cur),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        if (trend.unavailable)
          Text(
            context.tr('dashUnavailable'),
            style: const TextStyle(color: Dash.mute, fontSize: 12),
          )
        else if (c == null)
          const SizedBox.shrink()
        else
          DashBars(
            values: [for (final m in trend.value!) m.byCurrency[c] ?? 0],
            labels: [
              for (final m in trend.value!) DateFormat('MMM').format(m.month),
            ],
            format: (v) => NumberFormat.compact().format(v),
            height: 90,
          ),
      ],
    );
  }
}

class _CurrencyBlock extends StatelessWidget {
  const _CurrencyBlock({
    required this.currency,
    required this.received,
    required this.obligations,
    required this.showHeading,
  });

  final String currency;
  final Figure<Map<String, double>> received;
  final Figure<Map<String, ContributionTotals>> obligations;
  final bool showHeading;

  @override
  Widget build(BuildContext context) {
    // A currency with no figure of its own in a loaded set is a real zero; a
    // set that could not be read has no figure at all.
    final got = received.unavailable ? null : (received.value?[currency] ?? 0);
    final totals = obligations.unavailable
        ? null
        : (obligations.value?[currency] ?? const ContributionTotals());
    String money(double? v) => v == null ? '—' : formatMoney(v, currency);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Dash.paper,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showHeading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                currency,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Dash.navy,
                ),
              ),
            ),
          Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              _Metric(context.tr('dashReceived'), money(got), Dash.present),
              _Metric(
                context.tr('dashCollected'),
                money(totals?.paid),
                Dash.navyLight,
              ),
              _Metric(
                context.tr('dashOutstanding'),
                money(totals?.outstanding),
                (totals?.outstanding ?? 0) > 0 ? Dash.absent : Dash.mute,
              ),
            ],
          ),
          if (totals != null) ...[
            const SizedBox(height: 10),
            _Performance(totals),
          ],
        ],
      ),
    );
  }
}

/// How much of what is due has been paid, for one currency.
class _Performance extends StatelessWidget {
  const _Performance(this.totals);

  final ContributionTotals totals;

  @override
  Widget build(BuildContext context) {
    if (totals.due <= 0) {
      return Text(
        context.tr('dashNoDue'),
        style: const TextStyle(fontSize: 11, color: Dash.mute),
      );
    }
    final share = (totals.paid / totals.due).clamp(0, 1).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('dashPerformance'),
                style: const TextStyle(fontSize: 11, color: Dash.mute),
              ),
            ),
            Text(
              '${(share * 100).round()}%',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: Dash.navy,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: share,
            minHeight: 8,
            backgroundColor: Dash.line,
            color: Dash.gold,
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: 120),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: value == '—' ? Dash.mute : color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 11, color: Dash.mute)),
      ],
    ),
  );
}

/// Present, late, absent and excused over the last 30 days, the rate, and the
/// last weeks as bars.
class DashAttendancePanel extends StatelessWidget {
  const DashAttendancePanel({
    super.key,
    required this.attendance,
    required this.today,
    this.loading = false,
    this.onRetry,
    this.onOpen,
  });

  final Figure<AttendanceFigures> attendance;
  final DateTime today;
  final bool loading;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final a = attendance.value;
    return DashPanel(
      title: context.tr('dashAttendance'),
      icon: Icons.fact_check_rounded,
      period: context.tr('dashPeriodLast30'),
      loading: loading,
      unavailable: attendance.unavailable,
      onRetry: onRetry,
      trailing: onOpen == null
          ? null
          : IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: context.tr('attendance'),
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            ),
      child: a == null
          ? const SizedBox.shrink()
          : a.total == 0 && a.weeks.every((w) => w.records == 0)
          ? DashMessage(
              icon: Icons.event_busy_rounded,
              text: context.tr('dashNoAttendance'),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      a.rate == null ? '—' : '${a.rate!.round()}%',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: Dash.navy,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          context.tr('dashStatAttendance'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Dash.mute,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _Stack(a),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 18,
                  runSpacing: 6,
                  children: [
                    _Legend(context.tr('attPresent'), a.present, Dash.present),
                    _Legend(context.tr('attLate'), a.late, Dash.late),
                    _Legend(context.tr('attAbsent'), a.absent, Dash.absent),
                    _Legend(context.tr('attExcused'), a.excused, Dash.excused),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  '${context.tr('dashTrend')} · ${context.tr('dashPeriodLast6Weeks')}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Dash.mute,
                  ),
                ),
                const SizedBox(height: 8),
                DashBars(
                  values: [for (final w in a.weeks) w.rate],
                  labels: [
                    for (var i = 0; i < a.weeks.length; i++)
                      DateFormat('d MMM').format(
                        today.subtract(
                          Duration(days: 7 * (a.weeks.length - i) - 1),
                        ),
                      ),
                  ],
                  max: 100,
                  format: (v) => '${v.round()}%',
                  height: 80,
                ),
                if (a.recent.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    context.tr('dashRecentSessions'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Dash.mute,
                    ),
                  ),
                  for (final s in a.recent.take(4))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.title.isEmpty ? '—' : s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Dash.ink,
                              ),
                            ),
                          ),
                          Text(
                            DateFormat('d MMM').format(s.date),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Dash.mute,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${s.present}/${s.late}/${s.absent}/${s.excused}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Dash.mute,
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 38,
                            child: Text(
                              s.rate == null ? '—' : '${s.rate!.round()}%',
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: Dash.navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

class _Stack extends StatelessWidget {
  const _Stack(this.a);

  final AttendanceFigures a;

  @override
  Widget build(BuildContext context) {
    if (a.total == 0) {
      return Container(
        height: 10,
        decoration: BoxDecoration(
          color: Dash.line,
          borderRadius: BorderRadius.circular(5),
        ),
      );
    }
    Widget part(int n, Color c) => n == 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: n,
            child: Container(color: c),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            part(a.present, Dash.present),
            part(a.late, Dash.late),
            part(a.excused, Dash.excused),
            part(a.absent, Dash.absent),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.count, this.color);

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        '$count',
        style: const TextStyle(fontWeight: FontWeight.w800, color: Dash.navy),
      ),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 12, color: Dash.mute)),
    ],
  );
}

/// The next events, from the choirs' real event records.
class DashEventsPanel extends StatelessWidget {
  const DashEventsPanel({
    super.key,
    required this.events,
    this.loading = false,
    this.onRetry,
    this.onOpen,
    this.onOpenEvent,
    this.onCreate,
  });

  final Figure<List<EventBrief>> events;
  final bool loading;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;

  /// Starts a new event; null when this person may not make one.
  final VoidCallback? onCreate;
  final void Function(EventBrief event)? onOpenEvent;

  @override
  Widget build(BuildContext context) {
    final list = events.value ?? const <EventBrief>[];
    return DashPanel(
      title: context.tr('evUpcomingEvents'),
      icon: Icons.event_rounded,
      loading: loading,
      unavailable: events.unavailable,
      onRetry: onRetry,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onCreate != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: context.tr('dashActCreateEvent'),
              onPressed: onCreate,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
            ),
          if (onOpen != null)
            TextButton(onPressed: onOpen, child: Text(context.tr('evEvents'))),
        ],
      ),
      child: list.isEmpty
          ? DashMessage(
              icon: Icons.event_available_rounded,
              text: context.tr('dashNoEvents'),
            )
          : Column(
              children: [
                for (final e in list)
                  _EventRow(event: e, onTap: () => onOpenEvent?.call(e)),
              ],
            ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});

  final EventBrief event;
  final VoidCallback onTap;

  /// The kind of event, where it has one.
  String? get _category {
    final c = event.row['event_categories'];
    final name = c is Map ? '${c['name'] ?? ''}' : '';
    return name.isEmpty ? null : name;
  }

  @override
  Widget build(BuildContext context) {
    final start = event.startsAt;
    final endRaw = event.row['ends_at'];
    final end = endRaw == null ? null : DateTime.tryParse('$endRaw')?.toLocal();
    final time = DateFormat.Hm();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 50,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: Dash.navy,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    DateFormat('d').format(start),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    DateFormat('MMM').format(start).toUpperCase(),
                    style: const TextStyle(
                      color: Dash.gold,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Dash.ink,
                    ),
                  ),
                  if (_category != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        _category!,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7A5C14),
                        ),
                      ),
                    ),
                  Text(
                    [
                      time.format(start) +
                          (end == null ? '' : ' – ${time.format(end)}'),
                      if (event.venue.isNotEmpty) event.venue,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Dash.mute),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Dash.mute),
          ],
        ),
      ),
    );
  }
}

/// The latest real happenings, newest first, as the person is allowed to see
/// them.
class DashActivityPanel extends StatelessWidget {
  const DashActivityPanel({
    super.key,
    required this.activities,
    required this.now,
    this.loading = false,
    this.failed = false,
    this.onRetry,
  });

  final List<ActivityModel> activities;
  final DateTime now;
  final bool loading;

  /// Some of the activity could not be read.
  final bool failed;
  final VoidCallback? onRetry;

  static IconData _icon(ActivityType t) => switch (t) {
    ActivityType.memberJoined => Icons.person_add_alt_1_rounded,
    ActivityType.memberLeft => Icons.person_remove_rounded,
    ActivityType.attendanceRecorded => Icons.fact_check_rounded,
    ActivityType.paymentReceived => Icons.payments_rounded,
    ActivityType.eventCreated => Icons.event_rounded,
    ActivityType.choirUpdated => Icons.edit_note_rounded,
    ActivityType.userPromoted => Icons.trending_up_rounded,
    ActivityType.userDemoted => Icons.trending_down_rounded,
    ActivityType.joinApproved => Icons.how_to_reg_rounded,
    ActivityType.songAdded => Icons.library_music_rounded,
  };

  String _when(DateTime at) {
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return sameDay
        ? DateFormat.Hm().format(at)
        : DateFormat('d MMM · HH:mm').format(at);
  }

  @override
  Widget build(BuildContext context) {
    return DashPanel(
      title: context.tr('recentActivity'),
      icon: Icons.timeline_rounded,
      loading: loading,
      child: activities.isEmpty
          ? DashMessage(
              icon: failed ? Icons.cloud_off_rounded : Icons.timeline_rounded,
              text: failed
                  ? context.tr('dashUnavailable')
                  : context.tr('noRecentActivity'),
              action: failed && onRetry != null
                  ? TextButton(
                      onPressed: onRetry,
                      child: Text(context.tr('retry')),
                    )
                  : null,
            )
          : Column(
              children: [
                for (final a in activities.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Dash.goldSoft,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            _icon(a.type),
                            size: 18,
                            color: const Color(0xFF7A5C14),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr(a.title),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: Dash.ink,
                                ),
                              ),
                              if (a.description.isNotEmpty)
                                Text(
                                  a.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Dash.mute,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          _when(a.timestamp),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Dash.mute,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// One shortcut.
class DashActionItem {
  const DashActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// Shortcuts for what the person may do, as a row that wraps.
class DashQuickActions extends StatelessWidget {
  const DashQuickActions({super.key, required this.actions});

  final List<DashActionItem> actions;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('quickActions'),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: Dash.navy,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final a in actions)
              Material(
                color: Dash.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: a.onTap,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Dash.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(a.icon, size: 18, color: Dash.navyLight),
                        const SizedBox(width: 8),
                        Text(
                          a.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: Dash.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Who is in the choir: totals, how many are active, new and waiting for an
/// answer, and the voice parts.
class DashMembershipPanel extends StatelessWidget {
  const DashMembershipPanel({
    super.key,
    required this.members,
    required this.pendingRequests,
    required this.showRequests,
    this.loading = false,
    this.onRetry,
    this.onOpen,
    this.onApprove,
  });

  final Figure<MemberFigures> members;
  final Figure<int> pendingRequests;

  /// Whether this person may answer join requests.
  final bool showRequests;
  final bool loading;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;
  final VoidCallback? onApprove;

  static const _voiceColors = {
    'soprano': Dash.gold,
    'alto': Dash.navyLight,
    'tenor': Dash.navyMid,
    'bass': Dash.navy,
  };

  @override
  Widget build(BuildContext context) {
    final m = members.value;
    final rows = <DashShare>[
      if (m != null) ...[
        for (final v in voiceParts)
          if ((m.voices[v] ?? 0) > 0)
            DashShare(
              voicePartLabel(context, v),
              m.voices[v]!,
              _voiceColors[v]!,
            ),
        if ((m.voices[''] ?? 0) > 0)
          DashShare(context.tr('dashVoiceNotSet'), m.voices['']!, Dash.line),
      ],
    ];
    final anyRecorded =
        m != null && voiceParts.any((v) => (m.voices[v] ?? 0) > 0);
    return DashPanel(
      title: context.tr('dashMembership'),
      icon: Icons.groups_rounded,
      loading: loading,
      unavailable: members.unavailable,
      onRetry: onRetry,
      trailing: onOpen == null
          ? null
          : IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: context.tr('members'),
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            ),
      child: m == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 18,
                  runSpacing: 10,
                  children: [
                    DashMini(
                      label: context.tr('dashTotal'),
                      value: '${m.total}',
                    ),
                    DashMini(
                      label: context.tr('dashActive'),
                      value: '${m.active}',
                      color: Dash.present,
                    ),
                    DashMini(
                      label: context.tr('dashInactive'),
                      value: '${m.inactive}',
                      color: Dash.mute,
                    ),
                    DashMini(
                      label: context.tr('dashNew30'),
                      value: '${m.newMembers}',
                      color: Dash.navyLight,
                    ),
                    if (showRequests)
                      DashMini(
                        label: context.tr('dashAwaiting'),
                        value: pendingRequests.value?.toString(),
                        color: (pendingRequests.value ?? 0) > 0
                            ? Dash.late
                            : Dash.mute,
                        onTap: onApprove,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  context.tr('dashVoiceParts'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Dash.mute,
                  ),
                ),
                const SizedBox(height: 6),
                if (rows.isEmpty)
                  Text(
                    context.tr('dashNoMembers'),
                    style: const TextStyle(fontSize: 12, color: Dash.mute),
                  )
                else ...[
                  DashHBars(rows: rows),
                  if (!anyRecorded)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        context.tr('dashVoiceNoneRecorded'),
                        style: const TextStyle(fontSize: 11, color: Dash.mute),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

/// The platform as a whole, for the Super Admin.
class DashPlatformPanel extends StatelessWidget {
  const DashPlatformPanel({
    super.key,
    required this.platform,
    this.loading = false,
    this.onRetry,
    this.onOpenChoirs,
    this.onOpenRequests,
    this.onOpenAccounts,
  });

  final PlatformFigures platform;
  final bool loading;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenChoirs;
  final VoidCallback? onOpenRequests;
  final VoidCallback? onOpenAccounts;

  @override
  Widget build(BuildContext context) {
    final allDown =
        platform.choirs.unavailable &&
        platform.users.unavailable &&
        platform.newUsers.unavailable &&
        platform.newChoirs.unavailable &&
        platform.waitingChoirs.unavailable;
    String? n(Figure<int> f) => f.value?.toString();
    return DashPanel(
      title: context.tr('dashPlatform'),
      icon: Icons.public_rounded,
      period: context.tr('dashPeriodLast30'),
      loading: loading,
      unavailable: allDown,
      onRetry: onRetry,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 22,
            runSpacing: 12,
            children: [
              DashMini(
                label: context.tr('dashPlatformChoirs'),
                value: n(platform.choirs),
                onTap: onOpenChoirs,
              ),
              DashMini(
                label: context.tr('dashPlatformUsers'),
                value: n(platform.users),
                onTap: onOpenAccounts,
              ),
              DashMini(
                label: context.tr('dashPlatformNewUsers'),
                value: n(platform.newUsers),
                color: Dash.navyLight,
              ),
              DashMini(
                label: context.tr('dashPlatformNewChoirs'),
                value: n(platform.newChoirs),
                color: Dash.navyLight,
              ),
              DashMini(
                label: context.tr('dashPlatformWaiting'),
                value: n(platform.waitingChoirs),
                color: (platform.waitingChoirs.value ?? 0) > 0
                    ? Dash.late
                    : Dash.mute,
                onTap: onOpenRequests,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The latest announcements, for a member's dashboard.
class DashAnnouncementsPanel extends StatelessWidget {
  const DashAnnouncementsPanel({
    super.key,
    required this.announcements,
    this.loading = false,
    this.onOpen,
    this.onRetry,
  });

  final Figure<List<AnnouncementBrief>> announcements;
  final bool loading;
  final VoidCallback? onOpen;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final list = announcements.value ?? const <AnnouncementBrief>[];
    return DashPanel(
      title: context.tr('dashAnnouncements'),
      icon: Icons.campaign_rounded,
      loading: loading,
      unavailable: announcements.unavailable,
      onRetry: onRetry,
      trailing: onOpen == null
          ? null
          : TextButton(
              onPressed: onOpen,
              child: Text(context.tr('portalAnnouncements')),
            ),
      child: list.isEmpty
          ? DashMessage(
              icon: Icons.campaign_outlined,
              text: context.tr('dashNoAnnouncements'),
            )
          : Column(
              children: [
                for (final a in list)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.campaign_rounded,
                          size: 18,
                          color: Dash.gold,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            a.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: Dash.ink,
                            ),
                          ),
                        ),
                        Text(
                          DateFormat('d MMM').format(a.sentAt),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Dash.mute,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
