import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';

/// For moderators: reports to review, what has been hidden, who is
/// restricted, and the record of every moderation action. Content is hidden
/// or removed, never erased, and every action is logged with who and why.
class CmModerationTab extends StatefulWidget {
  const CmModerationTab({super.key, required this.ctx});

  final CmCtx ctx;

  @override
  State<CmModerationTab> createState() => _CmModerationTabState();
}

class _CmModerationTabState extends State<CmModerationTab> {
  ModerationQueue? _q;
  String _status = 'open';
  bool _loading = true;
  bool _failed = false;

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final q = await c.service.moderation(c.choirId, status: _status);
    if (!mounted) return;
    setState(() {
      _q = q;
      _failed = q == null;
      _loading = false;
    });
  }

  Future<void> _act(CommunityReport r, String action) async {
    String? note;
    if (action != 'restore') {
      note = await askCmText(
        context,
        title: context.tr('cmMod_$action'),
        label: context.tr('pjReason'),
      );
      if (note == null) return;
    }
    final kind = r.targetKind;
    final id = kind == 'post' ? r.postId : r.commentId;
    final err = await c.service.moderate(kind, id!, action, note: note);
    if (!mounted) return;
    if (err != null) {
      c.toast(context, err, error: true);
      return;
    }
    await c.service.resolveReport(r.id, 'resolved', note: note);
    c.toast(context, context.tr('cmModDone'));
    await _load();
  }

  Future<void> _dismiss(CommunityReport r) async {
    final note = await askCmText(
      context,
      title: context.tr('cmDismiss'),
      label: context.tr('pjReason'),
      required: false,
    );
    if (note == null) return;
    final err = await c.service.resolveReport(r.id, 'dismissed', note: note);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _restrict(CommunityReport r) async {
    final reason = await askCmText(
      context,
      title: context.tr('cmRestrict'),
      label: context.tr('pjReason'),
    );
    if (reason == null || r.authorId == null) return;
    final err = await c.service.restrict(c.choirId, r.authorId!, 7, reason);
    if (!mounted) return;
    c.toast(context, err ?? context.tr('cmRestricted7'), error: err != null);
    await _load();
  }

  Future<void> _lift(String userId) async {
    final err = await c.service.liftRestriction(c.choirId, userId);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y, HH:mm');
    final q = _q;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final s in const ['open', 'resolved', 'dismissed'])
                ChoiceChip(
                  label: Text(context.tr('cmReportStatus_$s')),
                  selected: _status == s,
                  onSelected: (_) {
                    _status = s;
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_failed)
            CmMessage(
              icon: Icons.error_outline,
              title: context.tr('cmLoadFailed'),
              action: TextButton(
                onPressed: _load,
                child: Text(context.tr('retry')),
              ),
            )
          else if (q != null) ...[
            if (q.reports.isEmpty)
              CmMessage(
                icon: Icons.verified_outlined,
                title: context.tr('cmNoReports'),
              )
            else
              for (final r in q.reports)
                CmCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.tr('cmTarget_${r.targetKind}')} · ${context.tr('cmReason_${r.reason}')}'
                        '${r.openReports > 1 ? ' · ${context.tr('cmReportsN').replaceAll('{n}', '${r.openReports}')}' : ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Dash.navy,
                        ),
                      ),
                      Text(
                        '${context.tr('cmReportedBy')} ${r.reporterName} · ${f.format(r.createdAt)}',
                        style: const TextStyle(fontSize: 12, color: Dash.mute),
                      ),
                      if ((r.details ?? '').isNotEmpty) Text('“${r.details}”'),
                      const Divider(),
                      Text(
                        '${r.authorName ?? ''} — ${context.tr('cmContentStatus_${r.contentStatus}')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        r.content ?? '',
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if ((r.resolutionNote ?? '').isNotEmpty)
                        Text(
                          '${context.tr('cmResolution')}: ${r.resolutionNote}',
                          style: const TextStyle(color: Dash.mute),
                        ),
                      if (r.status == 'open')
                        Wrap(
                          spacing: 8,
                          children: [
                            if (r.contentStatus == 'published')
                              OutlinedButton(
                                onPressed: () => _act(r, 'hide'),
                                child: Text(context.tr('cmMod_hide')),
                              ),
                            if (r.contentStatus != 'removed')
                              OutlinedButton(
                                onPressed: () => _act(r, 'remove'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Dash.absent,
                                ),
                                child: Text(context.tr('cmMod_remove')),
                              ),
                            if (r.contentStatus != 'published')
                              OutlinedButton(
                                onPressed: () => _act(r, 'restore'),
                                child: Text(context.tr('cmMod_restore')),
                              ),
                            TextButton(
                              onPressed: () => _dismiss(r),
                              child: Text(context.tr('cmDismiss')),
                            ),
                            TextButton(
                              onPressed: () => _restrict(r),
                              child: Text(context.tr('cmRestrict')),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            if (q.restrictions.isNotEmpty)
              CmCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('cmRestrictions'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Dash.navy,
                      ),
                    ),
                    for (final r in q.restrictions)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${r['name']}'),
                        subtitle: Text(
                          '${r['reason']} · ${context.tr('cmUntil')} ${f.format(DateTime.parse('${r['until']}').toLocal())}',
                        ),
                        trailing: TextButton(
                          onPressed: () => _lift('${r['user_id']}'),
                          child: Text(context.tr('cmLift')),
                        ),
                      ),
                  ],
                ),
              ),
            CmCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('cmModLog'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Dash.navy,
                    ),
                  ),
                  if (q.log.isEmpty)
                    Text(
                      context.tr('cmNoLog'),
                      style: const TextStyle(color: Dash.mute),
                    ),
                  for (final l in q.log)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${l['kind']} · ${l['action']}${'${l['note'] ?? ''}'.isEmpty ? '' : ' · ${l['note']}'}',
                      ),
                      subtitle: Text(
                        '${f.format(DateTime.parse('${l['created_at']}').toLocal())} · ${l['actor'] ?? ''}',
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
