import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';
import 'gov_profile_screen.dart';

/// The governance numbers for the choir, read from the database: board
/// members, office bearers, committees, upcoming meetings, pending decisions,
/// active and expired appointments, with the next meetings, recent decisions
/// and recent activity. A figure that cannot be read shows "—", never zero.
class GovOverviewCards extends StatefulWidget {
  const GovOverviewCards({super.key, required this.ctx, this.onOpen});

  final GovCtx ctx;

  /// Jump to a tab by its name (board, leadership, committees, meetings,
  /// decisions, history).
  final void Function(String tab)? onOpen;

  @override
  State<GovOverviewCards> createState() => _GovOverviewCardsState();
}

class _GovOverviewCardsState extends State<GovOverviewCards> {
  GovOverview? _o;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final o = await widget.ctx.service.overview(widget.ctx.choirId);
    if (mounted) {
      setState(() {
        _o = o;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    String? n(int? v) => v?.toString();
    Widget tile(String key, IconData icon, int? v, String tab, {String? sub}) =>
        DashStatTile(
          label: context.tr(key),
          icon: icon,
          value: n(v),
          subtitle: sub,
          unavailable: !_loading && v == null,
          loading: _loading,
          onTap: widget.onOpen == null ? null : () => widget.onOpen!(tab),
        );
    final tiles = [
      tile('gvBoardMembers', Icons.shield_outlined, o?.board, 'board'),
      tile('gvOfficeBearers', Icons.badge_outlined, o?.office, 'leadership'),
      tile(
        'gvActiveCommittees',
        Icons.account_tree_outlined,
        o?.committees,
        'committees',
      ),
      tile('gvUpcomingMeetings', Icons.event, o?.meetings, 'meetings'),
      tile('gvPendingDecisions', Icons.gavel, o?.pending, 'decisions'),
      tile(
        'gvActiveAppointments',
        Icons.verified_outlined,
        o?.active,
        'board',
        sub: o?.expiring == null || o!.expiring == 0
            ? null
            : context.tr('gvExpiringSoon').replaceAll('{n}', '${o.expiring}'),
      ),
      tile('gvExpiredAppointments', Icons.event_busy, o?.expired, 'history'),
    ];
    final f = DateFormat('d MMM y, HH:mm');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final cols = box.maxWidth >= 860 ? 4 : 2;
            final w = (box.maxWidth - (cols - 1) * 10) / cols;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final t in tiles) SizedBox(width: w, child: t)],
            );
          },
        ),
        const SizedBox(height: 12),
        if (o != null) ...[
          GovBox(
            title: context.tr('gvNextMeetings'),
            child: o.nextMeetings.isEmpty
                ? Text(
                    context.tr('gvNoMeetings'),
                    style: const TextStyle(color: Dash.mute),
                  )
                : Column(
                    children: [
                      for (final m in o.nextMeetings)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${m['title']}'),
                          subtitle: Text(
                            '${context.tr('gvMeetingType_${m['meeting_type']}')} · '
                            '${f.format(DateTime.parse('${m['held_at']}').toLocal())}'
                            '${'${m['venue'] ?? ''}'.isEmpty ? '' : ' · ${m['venue']}'}',
                          ),
                        ),
                    ],
                  ),
          ),
          GovBox(
            title: context.tr('gvRecentDecisions'),
            child: o.recentDecisions.isEmpty
                ? Text(
                    context.tr('gvNoDecisions'),
                    style: const TextStyle(color: Dash.mute),
                  )
                : Column(
                    children: [
                      for (final r in o.recentDecisions)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${'${r['resolution_no'] ?? ''}'.isEmpty ? '' : '${r['resolution_no']} · '}${r['title']}',
                          ),
                          trailing: Text(context.tr('gvRes_${r['status']}')),
                        ),
                    ],
                  ),
          ),
          GovBox(
            title: context.tr('gvRecentActivity'),
            child: o.recentActivity.isEmpty
                ? Text(
                    context.tr('gvNoHistory'),
                    style: const TextStyle(color: Dash.mute),
                  )
                : Column(
                    children: [
                      for (final h in o.recentActivity)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(govChangeText(context, h)),
                          subtitle: Text(
                            '${DateFormat('d MMM y, HH:mm').format(h.at)}${(h.by ?? '').isEmpty ? '' : ' · ${h.by}'}',
                          ),
                        ),
                    ],
                  ),
          ),
        ] else if (!_loading)
          GovMessage(
            icon: Icons.error_outline,
            title: context.tr('gvLoadFailed'),
            action: TextButton(
              onPressed: _load,
              child: Text(context.tr('retry')),
            ),
          ),
      ],
    );
  }
}
