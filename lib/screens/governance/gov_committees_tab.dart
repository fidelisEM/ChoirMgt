import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_appointments_tab.dart';
import 'gov_common.dart';
import 'gov_documents_tab.dart';
import 'gov_meetings_tab.dart';

/// The choir's committees. Each has a description, a chairperson, a
/// secretary, members with terms, its meetings and its documents. A person
/// may sit on several; sitting on one gives no seat anywhere else and no
/// extra access.
class GovCommitteesTab extends StatelessWidget {
  const GovCommitteesTab({super.key, required this.ctx});

  final GovCtx ctx;

  Future<void> _edit(BuildContext context, [GovCommittee? existing]) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _CommitteeDialog(ctx: ctx, committee: existing),
    );
    if (done == true) await ctx.reload();
  }

  Future<void> _export(BuildContext context, String kind) async {
    try {
      final now = DateTime.now();
      final f = DateFormat('d MMM y');
      final rows = await ctx.service.allAppointments(
        ctx.choirId,
        body: 'committee',
        scope: 'all',
      );
      final saved = await saveSections(
        kind: kind,
        fileName: 'governance_committees_${DateFormat('yyyyMMdd').format(now)}',
        title: '${context.tr('gvCommittees')}: ${ctx.choirName}',
        subtitle: ctx.choirName,
        period: f.format(now),
        currency: '',
        sections: GovReports(context.tr, f.format, now, ctx.swahili).committees(
          choir: ctx.choirName,
          by: ctx.userName,
          committees: ctx.committees,
          rows: rows,
        ),
      );
      if (context.mounted) {
        ctx.toast(
          context,
          saved != null
              ? context.tr('memberExportSuccess')
              : context.tr('memberExportFailed'),
          error: saved == null,
        );
      }
    } catch (e) {
      if (context.mounted) ctx.toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: ctx.reload,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _edit(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(context.tr('gvAddCommittee')),
              style: FilledButton.styleFrom(backgroundColor: Dash.navy),
            ),
            if (ctx.committees.isNotEmpty)
              PopupMenuButton<String>(
                onSelected: (k) => _export(context, k),
                itemBuilder: (_) => [
                  for (final k in const ['pdf', 'xlsx', 'csv'])
                    PopupMenuItem(
                      value: k,
                      child: Text(
                        '${context.tr('gvReport_committees')} · ${k.toUpperCase()}',
                      ),
                    ),
                ],
                child: Chip(
                  avatar: const Icon(Icons.download, size: 16),
                  label: Text(context.tr('gvReports')),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (ctx.committees.isEmpty)
          GovMessage(
            icon: Icons.account_tree_outlined,
            title: context.tr('gvNoCommittees'),
            body: context.tr('gvNoCommitteesBody'),
          ),
        for (final cm in ctx.committees)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => GovCommitteeScreen(ctx: ctx, committee: cm),
                  ),
                );
                await ctx.reload();
              },
              title: Text(
                cm.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                cm.description.isEmpty
                    ? context.tr('gvCommitteeStatus_${cm.status}')
                    : cm.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(
                context.tr('gvCommitteeStatus_${cm.status}'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: cm.isActive ? Dash.present : Dash.mute,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _CommitteeDialog extends StatefulWidget {
  const _CommitteeDialog({required this.ctx, this.committee});

  final GovCtx ctx;
  final GovCommittee? committee;

  @override
  State<_CommitteeDialog> createState() => _CommitteeDialogState();
}

class _CommitteeDialogState extends State<_CommitteeDialog> {
  late final _name = TextEditingController(text: widget.committee?.name ?? '');
  late final _desc = TextEditingController(
    text: widget.committee?.description ?? '',
  );
  late final _resp = TextEditingController(
    text: widget.committee?.responsibilities ?? '',
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _resp.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('gvNameRequired'));
      return;
    }
    setState(() => _saving = true);
    final c = widget.ctx;
    final err = await c.service.saveCommittee(
      id: widget.committee?.id,
      choirId: c.choirId,
      name: _name.text,
      description: _desc.text,
      responsibilities: _resp.text,
      createdBy: c.me,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err.contains('duplicate')
            ? context.tr('gvCommitteeExists')
            : err;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.tr(
        widget.committee == null ? 'gvAddCommittee' : 'gvEditCommittee',
      ),
    ),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.tr('gvCommitteeName'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _desc,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('evDescription'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _resp,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: context.tr('gvResponsibilities'),
                border: const OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Dash.absent),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(context.tr('evSave')),
      ),
    ],
  );
}

/// One committee: its members with terms, its meetings, its documents.
class GovCommitteeScreen extends StatefulWidget {
  const GovCommitteeScreen({
    super.key,
    required this.ctx,
    required this.committee,
  });

  final GovCtx ctx;
  final GovCommittee committee;

  @override
  State<GovCommitteeScreen> createState() => _GovCommitteeScreenState();
}

class _GovCommitteeScreenState extends State<GovCommitteeScreen> {
  List<BoardMeeting> _meetings = [];

  @override
  void initState() {
    super.initState();
    _loadMeetings();
  }

  Future<void> _loadMeetings() async {
    final all = await GovernanceService().meetings(widget.ctx.choirId);
    if (mounted) {
      setState(
        () => _meetings = [
          for (final m in all)
            if (m.committeeId == widget.committee.id) m,
        ],
      );
    }
  }

  Future<void> _dissolve() async {
    final reason = await askGovText(
      context,
      title: context.tr('gvDissolve'),
      label: context.tr('pjReason'),
    );
    if (reason == null) return;
    final c = widget.ctx;
    final err = await c.service.saveCommittee(
      id: widget.committee.id,
      choirId: c.choirId,
      name: widget.committee.name,
      description: widget.committee.description,
      responsibilities: widget.committee.responsibilities,
      status: 'dissolved',
    );
    if (!mounted) return;
    if (err != null) {
      c.toast(context, err, error: true);
      return;
    }
    await c.reload();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cm = widget.committee;
    final c = widget.ctx;
    final f = DateFormat('d MMM y');
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: Dash.paper,
        appBar: AppBar(
          title: Text(cm.name),
          backgroundColor: Dash.navy,
          foregroundColor: Colors.white,
          actions: [
            if (cm.isActive)
              IconButton(
                tooltip: context.tr('gvDissolve'),
                icon: const Icon(Icons.archive_outlined),
                onPressed: _dissolve,
              ),
          ],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Dash.gold,
            tabs: [
              Tab(text: context.tr('gvCommitteeMembers')),
              Tab(text: context.tr('gvMeetings')),
              Tab(text: context.tr('gvDocuments')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            Column(
              children: [
                if (cm.description.isNotEmpty || cm.responsibilities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        [
                          cm.description,
                          cm.responsibilities,
                        ].where((s) => s.isNotEmpty).join('\n'),
                        style: const TextStyle(color: Dash.mute),
                      ),
                    ),
                  ),
                Expanded(
                  child: GovAppointmentsTab(
                    ctx: c,
                    body: 'committee',
                    committeeId: cm.id,
                  ),
                ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_meetings.isEmpty)
                  GovMessage(
                    icon: Icons.event_note,
                    title: context.tr('gvNoMeetings'),
                  ),
                for (final m in _meetings)
                  Card(
                    elevation: 0,
                    child: ListTile(
                      onTap: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                GovMeetingScreen(ctx: c, meeting: m),
                          ),
                        );
                        await _loadMeetings();
                      },
                      title: Text(m.title),
                      subtitle: Text(
                        '${f.format(m.heldAt)} · ${context.tr('gvState_${m.state ?? 'held'}')}',
                      ),
                    ),
                  ),
              ],
            ),
            GovDocumentsTab(ctx: c, committeeId: cm.id),
          ],
        ),
      ),
    );
  }
}
