import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/dashboard_access.dart';
import '../../utils/dashboard_figures.dart';
import '../../utils/member_summaries.dart';
import 'dash_basics.dart';
import 'dash_header.dart';
import 'dash_palette.dart';
import 'dash_panels.dart';

/// The staff dashboard: a header, the summary figures, shortcuts, anything
/// that needs attention, and the finance, attendance, events and activity
/// sections. What appears is decided by [access] (what this person may see);
/// what each shows is decided by [figures] (a value, a dash when it could not
/// be read, or an honest zero). It only draws; the screen supplies the data.
class ExecutiveDashboard extends StatelessWidget {
  const ExecutiveDashboard({
    super.key,
    required this.name,
    required this.roleLabel,
    required this.now,
    required this.access,
    required this.figures,
    required this.loading,
    this.photoUrl,
    this.choirName,
    this.choirImageUrl,
    this.unread = 0,
    this.actions = const [],
    this.top = const [],
    this.attention = const [],
    this.onNotifications,
    this.onAccount,
    this.onRetry,
    this.onOpenMembers,
    this.onOpenAttendance,
    this.onOpenPayments,
    this.onOpenEvents,
    this.onOpenEvent,
    this.onOpenReports,
    this.onCreateEvent,
    this.onApprove,
    this.platform,
    this.onOpenChoirs,
    this.onOpenChoirRequests,
    this.onOpenAccounts,
  });

  final String name;
  final String roleLabel;
  final DateTime now;
  final String? photoUrl;
  final String? choirName;
  final String? choirImageUrl;
  final int unread;

  final ChoirAccess access;
  final DashboardFigures figures;
  final bool loading;
  final List<DashActionItem> actions;

  /// Shown under the header, before the figures.
  final List<Widget> top;

  /// Cards for things waiting on this person, shown above the sections.
  final List<Widget> attention;

  final VoidCallback? onNotifications;
  final VoidCallback? onAccount;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenMembers;
  final VoidCallback? onOpenAttendance;
  final VoidCallback? onOpenPayments;
  final VoidCallback? onOpenEvents;
  final void Function(EventBrief event)? onOpenEvent;

  /// Each of these is null when this person may not do it, and the matching
  /// button is then left out.
  final VoidCallback? onOpenReports;
  final VoidCallback? onCreateEvent;
  final VoidCallback? onApprove;

  /// The platform as a whole; only given to the Super Admin.
  final PlatformFigures? platform;
  final VoidCallback? onOpenChoirs;
  final VoidCallback? onOpenChoirRequests;
  final VoidCallback? onOpenAccounts;

  /// Width from which sections sit side by side.
  static const wide = 860.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final isWide = box.maxWidth >= wide;
        final tiles = _tiles(context);
        final panels = _panels(context);
        const gap = 16.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DashHeader(
              name: name,
              roleLabel: roleLabel,
              date: now,
              photoUrl: photoUrl,
              choirName: choirName,
              choirImageUrl: choirImageUrl,
              unread: unread,
              onNotifications: onNotifications,
              onAccount: onAccount,
            ),
            for (final w in top) ...[const SizedBox(height: gap), w],
            if (tiles.isNotEmpty) ...[
              const SizedBox(height: gap),
              _grid(
                tiles,
                box.maxWidth >= 700
                    ? tiles.length.clamp(1, 5)
                    : (box.maxWidth >= 560 ? 3 : 2),
                12,
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 20),
              DashQuickActions(actions: actions),
            ],
            for (final w in attention) ...[const SizedBox(height: gap), w],
            if (panels.isNotEmpty) ...[
              const SizedBox(height: 20),
              if (isWide)
                _columns(panels, gap)
              else
                for (final p in panels) ...[p, const SizedBox(height: gap)],
            ],
          ],
        );
      },
    );
  }

  /// [items] in rows of [columns], every tile in a row as tall as the tallest.
  Widget _grid(List<Widget> items, int columns, double gap) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += columns) {
      final row = items.skip(i).take(columns).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            // A last row with fewer tiles stretches them across the width
            // instead of leaving a gap.
            children: [
              for (var j = 0; j < row.length; j++) ...[
                if (j > 0) SizedBox(width: gap),
                Expanded(child: row[j]),
              ],
            ],
          ),
        ),
      );
      if (i + columns < items.length) rows.add(SizedBox(height: gap));
    }
    return Column(children: rows);
  }

  /// Panels in two columns, taking turns, so a short panel does not leave a
  /// gap beside a tall one.
  Widget _columns(List<Widget> panels, double gap) {
    final left = <Widget>[], right = <Widget>[];
    for (var i = 0; i < panels.length; i++) {
      (i.isEven ? left : right).addAll([panels[i], SizedBox(height: gap)]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(children: left)),
        SizedBox(width: gap),
        Expanded(child: Column(children: right)),
      ],
    );
  }

  List<Widget> _tiles(BuildContext context) {
    final f = figures;
    final m = f.members.value;
    final rate = f.attendance.value?.rate;
    final received = f.received.value;
    return [
      if (access.members)
        DashStatTile(
          label: context.tr('dashStatTotalMembers'),
          icon: Icons.groups_rounded,
          value: m?.total.toString(),
          subtitle: m == null
              ? null
              : '${m.inactive} ${context.tr('dashInactive')}',
          unavailable: !loading && f.members.unavailable,
          loading: loading,
          onTap: onOpenMembers,
        ),
      if (access.members)
        DashStatTile(
          label: context.tr('dashStatActiveMembers'),
          icon: Icons.verified_user_rounded,
          value: m?.active.toString(),
          subtitle: m == null
              ? null
              : '${m.newMembers} ${context.tr('dashNew30').toLowerCase()}',
          unavailable: !loading && f.members.unavailable,
          loading: loading,
          onTap: onOpenMembers,
        ),
      if (access.attendance)
        DashStatTile(
          label: context.tr('dashStatAttendance'),
          icon: Icons.fact_check_rounded,
          value: rate == null ? null : '${rate.round()}%',
          subtitle: f.attendance.hasValue && rate == null
              ? context.tr('dashNoAttendanceShort')
              : context.tr('dashPeriodLast30'),
          unavailable: !loading && f.attendance.unavailable,
          loading: loading,
          onTap: onOpenAttendance,
        ),
      if (access.finance)
        DashStatTile(
          label: context.tr('dashStatPayments'),
          icon: Icons.payments_rounded,
          // Each currency on its own line; a loaded month with no payments is
          // a real 0.
          lines: received == null
              ? null
              : received.isEmpty
              ? ['0']
              : [
                  for (final e
                      in (received.entries.toList()
                        ..sort((a, b) => a.key.compareTo(b.key))))
                    formatMoney(e.value, e.key),
                ],
          subtitle: context.tr('dashPeriodThisMonth'),
          unavailable: !loading && f.received.unavailable,
          loading: loading,
          onTap: onOpenPayments,
        ),
      if (access.events)
        DashStatTile(
          label: context.tr('dashStatEvents'),
          icon: Icons.event_rounded,
          value: f.upcomingEvents.value?.toString(),
          // The date of the next one, when there is one.
          subtitle: (f.nextEvents.value?.isNotEmpty ?? false)
              ? '${context.tr('dashNext')}: ${DateFormat('d MMM').format(f.nextEvents.value!.first.startsAt)}'
              : context.tr('dashUpcoming'),
          unavailable: !loading && f.upcomingEvents.unavailable,
          loading: loading,
          onTap: onOpenEvents,
        ),
    ];
  }

  List<Widget> _panels(BuildContext context) {
    final f = figures;
    return [
      if (platform != null)
        DashPlatformPanel(
          platform: platform!,
          loading: loading,
          onRetry: onRetry,
          onOpenChoirs: onOpenChoirs,
          onOpenRequests: onOpenChoirRequests,
          onOpenAccounts: onOpenAccounts,
        ),
      if (access.members)
        DashMembershipPanel(
          members: f.members,
          pendingRequests: f.pendingRequests,
          showRequests: access.requests,
          loading: loading,
          onRetry: onRetry,
          onOpen: onOpenMembers,
          onApprove: onApprove,
        ),
      if (access.finance)
        DashFinancePanel(
          received: f.received,
          obligations: f.obligations,
          trend: f.trend,
          recentPayments: f.recentPayments,
          loading: loading,
          onRetry: onRetry,
          onOpen: onOpenPayments,
          onOpenReports: onOpenReports,
        ),
      if (access.attendance)
        DashAttendancePanel(
          attendance: f.attendance,
          today: DateTime(now.year, now.month, now.day),
          loading: loading,
          onRetry: onRetry,
          onOpen: onOpenAttendance,
        ),
      if (access.events)
        DashEventsPanel(
          events: f.nextEvents,
          loading: loading,
          onRetry: onRetry,
          onOpen: onOpenEvents,
          onOpenEvent: onOpenEvent,
          onCreate: onCreateEvent,
        ),
      if (access.any)
        DashActivityPanel(
          activities: f.activities,
          now: now,
          loading: loading,
          failed: f.activitiesFailed,
          onRetry: onRetry,
        ),
    ];
  }
}

/// A small note under the dashboard that says the figures cover more than the
/// choir shown in the header.
class DashScopeNote extends StatelessWidget {
  const DashScopeNote({super.key, required this.choirs});

  final int choirs;

  @override
  Widget build(BuildContext context) {
    if (choirs < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        context.tr('dashScope').replaceAll('{n}', '$choirs'),
        style: const TextStyle(fontSize: 12, color: Dash.mute),
      ),
    );
  }
}
