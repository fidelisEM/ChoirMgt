import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';
import 'gov_documents_tab.dart';
import 'meeting_form_screen.dart';

const _types = [
  'board',
  'executive',
  'committee',
  'agm',
  'emergency',
  'special',
];

/// Governance meetings: board, executive, committee, annual general,
/// emergency and special. Each is linked to its body, has invitees,
/// attendance, minutes and attachments, and can be cancelled with a reason.
class GovMeetingsTab extends StatefulWidget {
  const GovMeetingsTab({super.key, required this.ctx});

  final GovCtx ctx;

  @override
  State<GovMeetingsTab> createState() => _GovMeetingsTabState();
}

class _GovMeetingsTabState extends State<GovMeetingsTab> {
  final _search = TextEditingController();
  List<BoardMeeting> _all = [];
  Map<String, List<MeetingMark>> _marks = {};
  String? _type;
  String? _state;
  String? _committee;
  bool _loading = true;
  String? _error;

  GovCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final meetings = await GovernanceService().meetings(c.choirId);
      final marks = await c.service.choirMarks(c.choirId);
      final by = <String, List<MeetingMark>>{};
      for (final m in marks) {
        by.putIfAbsent(m.meetingId, () => []).add(m);
      }
      if (!mounted) return;
      setState(() {
        _all = meetings..sort((a, b) => b.heldAt.compareTo(a.heldAt));
        _marks = by;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  List<BoardMeeting> get _shown {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final m in _all)
        if ((_type == null || m.type == _type) &&
            (_state == null || (m.state ?? 'held') == _state) &&
            (_committee == null || m.committeeId == _committee) &&
            (q.isEmpty ||
                m.title.toLowerCase().contains(q) ||
                m.venue.toLowerCase().contains(q)))
          m,
    ];
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            MeetingFormScreen(choirId: c.choirId, committees: c.committees),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _export(String kind, String report) async {
    try {
      final now = DateTime.now();
      final f = DateFormat('d MMM y');
      final r = GovReports(context.tr, f.format, now, c.swahili);
      final sections = report == 'attendance'
          ? r.boardAttendance(
              choir: c.choirName,
              by: c.userName,
              names: c.names,
              marks: [
                for (final m in _all.where(
                  (m) => m.type == 'board' || m.type == 'executive',
                ))
                  ...?_marks[m.id],
              ],
            )
          : r.meetings(
              choir: c.choirName,
              by: c.userName,
              meetings: _shown,
              marks: _marks,
            );
      final saved = await saveSections(
        kind: kind,
        fileName: 'governance_meetings_${DateFormat('yyyyMMdd').format(now)}',
        title: '${context.tr('gvMeetings')}: ${c.choirName}',
        subtitle: c.choirName,
        period: f.format(now),
        currency: '',
        sections: sections,
      );
      if (!mounted) return;
      c.toast(
        context,
        saved != null
            ? context.tr('memberExportSuccess')
            : context.tr('memberExportFailed'),
        error: saved == null,
      );
    } catch (e) {
      if (mounted) c.toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y, HH:mm');
    InputDecoration deco(String l) => InputDecoration(
      labelText: l,
      isDense: true,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: AppColors.surface,
    );
    final shown = _shown;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add, size: 18),
                label: Text(context.tr('gvNewMeeting')),
                style: FilledButton.styleFrom(backgroundColor: Dash.navy),
              ),
              PopupMenuButton<(String, String)>(
                onSelected: (v) => _export(v.$1, v.$2),
                itemBuilder: (_) => [
                  for (final rep in const ['meetings', 'attendance'])
                    for (final k in const ['pdf', 'xlsx', 'csv'])
                      PopupMenuItem(
                        value: (k, rep),
                        child: Text(
                          '${context.tr('gvReport_$rep')} · ${k.toUpperCase()}',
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
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: deco(
                    context.tr('gvSearch'),
                  ).copyWith(prefixIcon: const Icon(Icons.search, size: 18)),
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _type,
                  decoration: deco(context.tr('gvMeetingType')),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(context.tr('mdAll')),
                    ),
                    for (final t in _types)
                      DropdownMenuItem(
                        value: t,
                        child: Text(context.tr('gvMeetingType_$t')),
                      ),
                  ],
                  onChanged: (v) => setState(() => _type = v),
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _state,
                  decoration: deco(context.tr('evStatus')),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(context.tr('mdAll')),
                    ),
                    for (final s in const ['scheduled', 'held', 'cancelled'])
                      DropdownMenuItem(
                        value: s,
                        child: Text(context.tr('gvState_$s')),
                      ),
                  ],
                  onChanged: (v) => setState(() => _state = v),
                ),
              ),
              if (c.committees.isNotEmpty)
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _committee,
                    decoration: deco(context.tr('gvCommittee')),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(context.tr('mdAll')),
                      ),
                      for (final cm in c.committees)
                        DropdownMenuItem(value: cm.id, child: Text(cm.name)),
                    ],
                    onChanged: (v) => setState(() => _committee = v),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            GovMessage(
              icon: Icons.error_outline,
              title: context.tr('gvLoadFailed'),
              body: _error!,
              action: TextButton(
                onPressed: _load,
                child: Text(context.tr('retry')),
              ),
            )
          else if (shown.isEmpty)
            GovMessage(
              icon: Icons.event_note,
              title: context.tr('gvNoMeetings'),
              body: context.tr('gvNoMeetingsBody'),
            )
          else
            for (final m in shown)
              Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => GovMeetingScreen(ctx: c, meeting: m),
                      ),
                    );
                    await _load();
                  },
                  title: Text(
                    m.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      decoration: m.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  subtitle: Text(
                    [
                      context.tr('gvMeetingType_${m.type}'),
                      if (m.committeeId != null) c.committeeName(m.committeeId),
                      f.format(m.heldAt),
                      if (m.venue.isNotEmpty) m.venue,
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  trailing: Text(
                    context.tr('gvState_${m.state ?? 'held'}'),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: switch (m.state) {
                        'cancelled' => Dash.absent,
                        'scheduled' => Dash.navyLight,
                        _ => Dash.present,
                      },
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// One meeting: details, invitees and attendance, minutes, attachments,
/// and the steps to mark it held or cancel it.
class GovMeetingScreen extends StatefulWidget {
  const GovMeetingScreen({super.key, required this.ctx, required this.meeting});

  final GovCtx ctx;
  final BoardMeeting meeting;

  @override
  State<GovMeetingScreen> createState() => _GovMeetingScreenState();
}

class _GovMeetingScreenState extends State<GovMeetingScreen> {
  late BoardMeeting _m = widget.meeting;
  List<MeetingMark> _marks = [];
  List<GovChange> _history = [];
  bool _loading = true;
  bool _busy = false;

  GovCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final meetings = await GovernanceService().meetings(c.choirId);
    final fresh = meetings.where((x) => x.id == _m.id).firstOrNull;
    final marks = await c.service.marks(_m.id);
    final history = await c.service.changesFor('meeting', _m.id);
    if (!mounted) return;
    setState(() {
      if (fresh != null) _m = fresh;
      _marks = marks;
      _history = history;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MeetingFormScreen(
          choirId: c.choirId,
          meeting: _m,
          committees: c.committees,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _invite() async {
    setState(() => _busy = true);
    final r = await c.service.invite(_m.id);
    if (!mounted) return;
    setState(() => _busy = false);
    c.toast(
      context,
      r.error ?? context.tr('gvInvitedN').replaceAll('{n}', '${r.count}'),
      error: r.error != null,
    );
    await _load();
  }

  Future<void> _cancel() async {
    final why = await askGovText(
      context,
      title: context.tr('gvCancelMeeting'),
      label: context.tr('pjReason'),
    );
    if (why == null) return;
    final err = await c.service.cancelMeeting(_m.id, why);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _markHeld() async {
    final saved = await GovernanceService().saveMeeting(
      BoardMeeting(
        id: _m.id,
        choirId: _m.choirId,
        title: _m.title,
        kind: _m.kind,
        heldAt: _m.heldAt,
        venue: _m.venue,
        agenda: _m.agenda,
        minutes: _m.minutes,
        approved: _m.approved,
        meetingType: _m.type,
        committeeId: _m.committeeId,
        state: 'held',
      ),
      createdBy: c.me,
    );
    if (!mounted) return;
    if (!saved) c.toast(context, context.tr('evSaveFailed'), error: true);
    await _load();
  }

  Future<void> _mark(MeetingMark m, String status) async {
    String? reason;
    if (status == 'excused') {
      reason = await askGovText(
        context,
        title: context.tr('atExcused'),
        label: context.tr('pjReason'),
        required: false,
        lines: 2,
      );
      if (reason == null) return;
    }
    final err = await c.service.setMark(
      _m.id,
      m.memberId,
      status,
      reason: reason,
      by: c.me,
    );
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('EEE d MMM y, HH:mm');
    final counts = meetingCounts(_marks);
    final scheduled = (_m.state ?? 'held') == 'scheduled';
    final editable = !_m.isCancelled;
    final people = c.byId;
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(_m.title, overflow: TextOverflow.ellipsis),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        actions: [
          if (editable)
            IconButton(
              tooltip: context.tr('gvEditMeeting'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: _edit,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GovBox(
                  title: context.tr('gvMeetingDetails'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.tr('gvMeetingType')}: ${context.tr('gvMeetingType_${_m.type}')}'
                        '${_m.committeeId == null ? '' : ' · ${c.committeeName(_m.committeeId)}'}',
                      ),
                      Text(f.format(_m.heldAt)),
                      if (_m.venue.isNotEmpty) Text(_m.venue),
                      Text(
                        '${context.tr('evStatus')}: ${context.tr('gvState_${_m.state ?? 'held'}')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (_m.isCancelled &&
                          (_m.cancelledReason ?? '').isNotEmpty)
                        Text(
                          '${context.tr('gvCancelledBecause')}: ${_m.cancelledReason}',
                          style: const TextStyle(color: Dash.absent),
                        ),
                      if (_m.agenda.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          context.tr('gvAgenda'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(_m.agenda),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (scheduled)
                            OutlinedButton.icon(
                              onPressed: _markHeld,
                              icon: const Icon(Icons.check, size: 18),
                              label: Text(context.tr('gvMarkHeld')),
                            ),
                          if (scheduled)
                            OutlinedButton.icon(
                              onPressed: _cancel,
                              icon: const Icon(Icons.event_busy, size: 18),
                              label: Text(context.tr('gvCancelMeeting')),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Dash.absent,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                GovBox(
                  title: context.tr('gvInviteesAttendance'),
                  action: editable
                      ? TextButton(
                          onPressed: _busy ? null : _invite,
                          child: Text(context.tr('gvInvite')),
                        )
                      : null,
                  child: _marks.isEmpty
                      ? Text(
                          context.tr('gvNoInvitees'),
                          style: TextStyle(color: Dash.mute),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 14,
                              children: [
                                Text(
                                  '${context.tr('atPresent')}: ${counts.present}',
                                ),
                                Text('${context.tr('atLate')}: ${counts.late}'),
                                Text(
                                  '${context.tr('atAbsent')}: ${counts.absent}',
                                ),
                                Text(
                                  '${context.tr('atExcused')}: ${counts.excused}',
                                ),
                                Text(
                                  '${context.tr('atRate')}: ${counts.rate == null ? '—' : '${counts.rate!.toStringAsFixed(1)}%'}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const Divider(),
                            for (final m in _marks)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(people[m.memberId]?.name ?? '—'),
                                subtitle: (m.reason ?? '').isEmpty
                                    ? null
                                    : Text(m.reason!),
                                trailing: editable
                                    ? DropdownButton<String>(
                                        value: m.status,
                                        underline: const SizedBox.shrink(),
                                        items: [
                                          for (final s in const [
                                            'invited',
                                            'present',
                                            'late',
                                            'absent',
                                            'excused',
                                          ])
                                            DropdownMenuItem(
                                              value: s,
                                              child: Text(
                                                s == 'invited'
                                                    ? context.tr('gvNotMarked')
                                                    : context.tr(
                                                        'at${s[0].toUpperCase()}${s.substring(1)}',
                                                      ),
                                              ),
                                            ),
                                        ],
                                        onChanged: (v) =>
                                            v == null || v == m.status
                                            ? null
                                            : _mark(m, v),
                                      )
                                    : Text(m.status),
                              ),
                          ],
                        ),
                ),
                GovBox(
                  title: context.tr('gvMinutes'),
                  action: editable
                      ? TextButton(
                          onPressed: _edit,
                          child: Text(context.tr('gvEditMinutes')),
                        )
                      : null,
                  child: _m.minutes.isEmpty
                      ? Text(
                          context.tr('gvNoMinutes'),
                          style: TextStyle(color: Dash.mute),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _m.approved
                                  ? context.tr('gvApproved')
                                  : context.tr('evDraft'),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _m.approved ? Dash.present : Dash.late,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(_m.minutes),
                          ],
                        ),
                ),
                GovBox(
                  title: context.tr('gvAttachments'),
                  child: SizedBox(
                    height: 320,
                    child: GovDocumentsTab(
                      ctx: c,
                      meetingId: _m.id,
                      embedded: true,
                    ),
                  ),
                ),
                if (_history.isNotEmpty)
                  GovBox(
                    title: context.tr('gvHistory'),
                    child: Column(
                      children: [
                        for (final h in _history)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '${context.tr('gvAction_${h.action}')}: ${h.oldValue ?? '—'} → ${h.newValue ?? '—'}',
                            ),
                            subtitle: Text(
                              '${DateFormat('d MMM y, HH:mm').format(h.at)}${(h.by ?? '').isEmpty ? '' : ' · ${h.by}'}',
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
