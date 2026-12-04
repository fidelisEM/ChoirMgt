import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';

/// Totals of community activity for leaders, for a chosen period. Counts
/// only: nothing here says what any one member did, and prayer and welfare
/// posts are left out of the counts.
class CmInsightsTab extends StatefulWidget {
  const CmInsightsTab({super.key, required this.ctx});

  final CmCtx ctx;

  @override
  State<CmInsightsTab> createState() => _CmInsightsTabState();
}

class _CmInsightsTabState extends State<CmInsightsTab> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  CommunitySummary? _s;
  bool _loading = true;

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final s = await c.service.summary(c.choirId, _from, _to);
    if (mounted) {
      setState(() {
        _s = s;
        _loading = false;
      });
    }
  }

  Future<void> _pick() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (r == null) return;
    _from = r.start;
    _to = r.end;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    String? n(int? v) => v?.toString();
    Widget tile(String key, IconData icon, int? v) => DashStatTile(
      label: context.tr(key),
      icon: icon,
      value: n(v),
      unavailable: !_loading && v == null,
      loading: _loading,
    );
    final tiles = [
      tile('cmInsPosts', Icons.forum_outlined, s?.posts),
      tile('cmInsAnnouncements', Icons.campaign_outlined, s?.announcements),
      tile('cmInsContributors', Icons.people_outline, s?.contributors),
      tile('cmInsComments', Icons.chat_bubble_outline, s?.comments),
      tile('cmInsReports', Icons.flag_outlined, s?.reports),
      tile('cmInsModeration', Icons.shield_outlined, s?.moderation),
    ];
    final f = DateFormat('d MMM y');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.date_range, size: 18),
          label: Text('${f.format(_from)} – ${f.format(_to)}'),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final cols = box.maxWidth >= 700 ? 3 : 2;
            final w = (box.maxWidth - (cols - 1) * 10) / cols;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final t in tiles) SizedBox(width: w, child: t)],
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          context.tr('cmInsNote'),
          style: const TextStyle(fontSize: 12, color: Dash.mute),
        ),
        if (!_loading && s == null)
          CmMessage(
            icon: Icons.error_outline,
            title: context.tr('cmLoadFailed'),
            action: TextButton(
              onPressed: _load,
              child: Text(context.tr('retry')),
            ),
          ),
      ],
    );
  }
}
