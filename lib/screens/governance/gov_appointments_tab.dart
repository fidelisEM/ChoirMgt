import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';
import 'gov_positions_screen.dart';
import 'gov_profile_screen.dart';

/// Board members, or the choir's office bearers: who serves, in which seat,
/// for which term, with vacancies, history and reports. One screen for both
/// because they are the same kind of record, but a seat in one never creates
/// a seat in the other.
class GovAppointmentsTab extends StatefulWidget {
  const GovAppointmentsTab({
    super.key,
    required this.ctx,
    required this.body,
    this.committeeId,
  });

  final GovCtx ctx;

  /// board, office or committee.
  final String body;

  /// For a committee: which one.
  final String? committeeId;

  @override
  State<GovAppointmentsTab> createState() => _GovAppointmentsTabState();
}

class _GovAppointmentsTabState extends State<GovAppointmentsTab> {
  final _search = TextEditingController();
  String _scope = 'current';
  String? _phase; // active | expired, within current
  String? _positionId;
  DateTime? _from;
  DateTime? _to;
  int _page = 0;
  static const _size = 20;

  GovPage? _list;
  List<GovAppointment> _current = [];
  bool _loading = true;
  String? _error;
  int _seq = 0;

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
    final mine = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        c.service.appointments(
          c.choirId,
          body: widget.body,
          committeeId: widget.committeeId,
          scope: _scope,
          positionId: _positionId,
          from: _from,
          to: _to,
          query: _search.text,
          limit: _size,
          offset: _page * _size,
        ),
        c.service.allAppointments(
          c.choirId,
          body: widget.body,
          committeeId: widget.committeeId,
          scope: 'current',
        ),
      ]);
      if (!mounted || mine != _seq) return;
      setState(() {
        _list = results[0] as GovPage;
        _current = results[1] as List<GovAppointment>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || mine != _seq) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _changed() async {
    await c.reload();
    if (mounted) await _load();
  }

  List<GovPosition> get _positions => c.positionsOf(widget.body);

  Composition get _composition =>
      Composition.of(_positions, _current, DateTime.now());

  // ------------------------------------------------------------- actions

  Future<void> _add([GovPosition? position]) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => AppointmentDialog(
        ctx: c,
        body: widget.body,
        committeeId: widget.committeeId,
        current: _current,
        position: position,
      ),
    );
    if (done == true) await _changed();
  }

  Future<void> _edit(GovAppointment a) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => AppointmentDialog(
        ctx: c,
        body: widget.body,
        committeeId: widget.committeeId,
        current: _current,
        existing: a,
      ),
    );
    if (done == true) await _changed();
  }

  Future<void> _end(GovAppointment a, String status) async {
    String? reason;
    if (status == 'resigned' || status == 'removed' || status == 'suspended') {
      reason = await askGovText(
        context,
        title: context.tr('gvEnd_$status'),
        label: context.tr('pjReason'),
      );
      if (reason == null) return;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(d.tr('gvEnd_$status')),
          content: Text(a.name),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(d.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(d.tr('pjConfirm')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    final err = await c.service.endAppointment(a.id, status, reason: reason);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _changed();
  }

  Future<void> _closeExpired() async {
    final r = await c.service.completeExpired(c.choirId);
    if (!mounted) return;
    if (r.error != null) {
      c.toast(context, r.error!, error: true);
    } else {
      c.toast(context, context.tr('gvClosedN').replaceAll('{n}', '${r.count}'));
    }
    await _changed();
  }

  Future<void> _export(String kind, String report) async {
    try {
      final now = DateTime.now();
      final f = DateFormat('d MMM y');
      final r = GovReports(context.tr, f.format, now, c.swahili);
      final title = context.tr(
        widget.body == 'board' ? 'gvBoardMembers' : 'gvLeadership',
      );
      List<GovAppointment> rows;
      List sections;
      switch (report) {
        case 'composition':
          sections = r.composition(
            choir: c.choirName,
            by: c.userName,
            title: context.tr('gvCompositionReport'),
            comp: _composition,
          );
        case 'tenure':
          rows = await c.service.allAppointments(
            c.choirId,
            body: widget.body,
            committeeId: widget.committeeId,
          );
          sections = r.tenure(choir: c.choirName, by: c.userName, rows: rows);
        case 'former':
          rows = await c.service.allAppointments(
            c.choirId,
            body: widget.body,
            committeeId: widget.committeeId,
            scope: 'former',
          );
          sections = r.tenure(
            choir: c.choirName,
            by: c.userName,
            rows: rows,
            titleKey: 'gvFormerReport',
          );
        default:
          sections = r.current(
            choir: c.choirName,
            by: c.userName,
            title: title,
            rows: _current,
            contact: _current.any((a) => a.phone != null),
          );
      }
      final saved = await saveSections(
        kind: kind,
        fileName:
            'governance_${widget.body}_${report}_${DateFormat('yyyyMMdd').format(now)}',
        title: '$title: ${c.choirName}',
        subtitle: c.choirName,
        period: f.format(now),
        currency: '',
        sections: sections.cast(),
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

  Future<void> _pickDate(bool from) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() {
      from ? _from = d : _to = d;
      _page = 0;
    });
    _load();
  }

  // --------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final noPositions = _positions.isEmpty;
    return RefreshIndicator(
      onRefresh: _changed,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _toolbar(noPositions),
          const SizedBox(height: 12),
          if (noPositions)
            GovMessage(
              icon: Icons.tune,
              title: context.tr('gvNoPositions'),
              body: context.tr('gvNoPositionsBody'),
              action: c.canConfigure
                  ? FilledButton(
                      onPressed: _setUpPositions,
                      child: Text(context.tr('gvUseStandard')),
                    )
                  : null,
            )
          else ...[
            _compositionBox(),
            _filters(),
            const SizedBox(height: 8),
            _body(),
            _pager(),
          ],
        ],
      ),
    );
  }

  Future<void> _setUpPositions() async {
    final err = await c.service.seedPositions(c.choirId);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _changed();
  }

  Widget _toolbar(bool noPositions) => Wrap(
    spacing: 8,
    runSpacing: 8,
    alignment: WrapAlignment.end,
    children: [
      if (!noPositions)
        FilledButton.icon(
          onPressed: () => _add(),
          icon: const Icon(Icons.person_add_alt, size: 18),
          label: Text(
            context.tr(
              widget.body == 'board' ? 'gvAddBoardMember' : 'gvAssignOffice',
            ),
          ),
          style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        ),
      if (c.canConfigure && widget.committeeId == null)
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => GovPositionsScreen(ctx: c, body: widget.body),
              ),
            );
            await _changed();
          },
          icon: const Icon(Icons.tune, size: 18),
          label: Text(context.tr('gvPositions')),
        ),
      if (!noPositions)
        OutlinedButton.icon(
          onPressed: _closeExpired,
          icon: const Icon(Icons.event_busy, size: 18),
          label: Text(context.tr('gvCloseExpired')),
        ),
      if (!noPositions)
        PopupMenuButton<(String, String)>(
          tooltip: context.tr('memberExportMembers'),
          onSelected: (v) => _export(v.$1, v.$2),
          itemBuilder: (_) => [
            for (final rep in const [
              'current',
              'composition',
              'tenure',
              'former',
            ])
              for (final kind in const ['pdf', 'xlsx', 'csv'])
                PopupMenuItem(
                  value: (kind, rep),
                  child: Text(
                    '${context.tr('gvReport_$rep')} · ${kind.toUpperCase()}',
                  ),
                ),
          ],
          child: Chip(
            avatar: const Icon(Icons.download, size: 16),
            label: Text(context.tr('gvReports')),
          ),
        ),
    ],
  );

  Widget _compositionBox() {
    final comp = _composition;
    final swahili = c.swahili;
    return GovBox(
      title: context.tr('gvComposition'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _stat('gvServing', '${comp.members}'),
              _stat('gvSeats', '${comp.seats}'),
              _stat('gvFilled', '${comp.filledSeats}'),
              _stat(
                'gvVacant',
                '${comp.vacantSeats}',
                warn: comp.vacantSeats > 0,
              ),
              _stat('gvExpiring', '${comp.expiring}', warn: comp.expiring > 0),
            ],
          ),
          const Divider(height: 18),
          for (final l in comp.lines)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l.position.label(swahili: swahili)),
              subtitle: Text(
                l.holders.isEmpty
                    ? context.tr('gvVacantPosition')
                    : l.holders.map((h) => h.name).join(', '),
                style: TextStyle(
                  color: l.holders.isEmpty ? Dash.absent : Dash.mute,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.position.seats == null
                        ? '${l.filled}'
                        : '${l.filled}/${l.position.seats}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (l.isVacant)
                    TextButton(
                      onPressed: () => _add(l.position),
                      child: Text(context.tr('gvFill')),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _stat(String key, String value, {bool warn = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(context.tr(key), style: TextStyle(fontSize: 11, color: Dash.mute)),
      Text(
        value,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: warn ? Dash.absent : Dash.navy,
        ),
      ),
    ],
  );

  Widget _filters() {
    final f = DateFormat('d MMM y');
    InputDecoration deco(String l) => InputDecoration(
      labelText: l,
      isDense: true,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: AppColors.surface,
    );
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 240,
          child: TextField(
            controller: _search,
            onSubmitted: (_) {
              _page = 0;
              _load();
            },
            decoration: deco(
              context.tr('gvSearch'),
            ).copyWith(prefixIcon: const Icon(Icons.search, size: 18)),
          ),
        ),
        SizedBox(
          width: 170,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _scope,
            decoration: deco(context.tr('evStatus')),
            items: [
              for (final s in const ['current', 'former', 'all'])
                DropdownMenuItem(
                  value: s,
                  child: Text(context.tr('gvScope_$s')),
                ),
            ],
            onChanged: (v) {
              _scope = v ?? 'current';
              _phase = null;
              _page = 0;
              _load();
            },
          ),
        ),
        if (_scope == 'current')
          SizedBox(
            width: 160,
            child: DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _phase,
              decoration: deco(context.tr('gvTermState')),
              items: [
                DropdownMenuItem(value: null, child: Text(context.tr('mdAll'))),
                DropdownMenuItem(
                  value: 'active',
                  child: Text(context.tr('gvPhase_active')),
                ),
                DropdownMenuItem(
                  value: 'expired',
                  child: Text(context.tr('gvPhase_expired')),
                ),
              ],
              onChanged: (v) => setState(() => _phase = v),
            ),
          ),
        SizedBox(
          width: 190,
          child: DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: _positionId,
            decoration: deco(context.tr('gvPosition')),
            items: [
              DropdownMenuItem(value: null, child: Text(context.tr('mdAll'))),
              for (final p in _positions)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(p.label(swahili: c.swahili)),
                ),
            ],
            onChanged: (v) {
              _positionId = v;
              _page = 0;
              _load();
            },
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _pickDate(true),
          icon: const Icon(Icons.event, size: 18),
          label: Text(
            _from == null
                ? context.tr('gvTermFrom')
                : '${context.tr('gvTermFrom')}: ${f.format(_from!)}',
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _pickDate(false),
          icon: const Icon(Icons.event, size: 18),
          label: Text(
            _to == null
                ? context.tr('gvTermTo')
                : '${context.tr('gvTermTo')}: ${f.format(_to!)}',
          ),
        ),
        if (_from != null ||
            _to != null ||
            _positionId != null ||
            _search.text.isNotEmpty)
          TextButton.icon(
            onPressed: () {
              _search.clear();
              _from = _to = _positionId = null;
              _page = 0;
              _load();
            },
            icon: const Icon(Icons.clear),
            label: Text(context.tr('mdClear')),
          ),
      ],
    );
  }

  Widget _body() {
    if (_loading && _list == null) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return GovMessage(
        icon: Icons.error_outline,
        title: context.tr('gvLoadFailed'),
        body: _error!,
        action: TextButton(onPressed: _load, child: Text(context.tr('retry'))),
      );
    }
    final now = DateTime.now();
    final rows = [
      for (final a in _list?.rows ?? const <GovAppointment>[])
        if (_phase == null || a.phase(now) == _phase) a,
    ];
    if (rows.isEmpty) {
      return GovMessage(
        icon: Icons.groups_outlined,
        title: context.tr('gvNoAppointments'),
        body: context.tr('gvNoAppointmentsBody'),
      );
    }
    final f = DateFormat('d MMM y');
    return Opacity(
      opacity: _loading ? 0.5 : 1,
      child: Column(
        children: [
          for (final a in rows)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => GovProfileScreen(
                      ctx: c,
                      memberId: a.memberId,
                      name: a.name,
                    ),
                  ),
                ),
                leading: CircleAvatar(
                  backgroundColor: Dash.goldSoft,
                  foregroundImage: a.photo == null || a.photo!.isEmpty
                      ? null
                      : NetworkImage(a.photo!),
                  child: Text(
                    a.name.isEmpty
                        ? '?'
                        : a.name.characters.first.toUpperCase(),
                    style: const TextStyle(
                      color: Dash.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                title: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    a.position(swahili: c.swahili),
                    if ((a.memberNumber ?? '').isNotEmpty) a.memberNumber!,
                    '${f.format(a.termStart)} → ${a.termEnd == null ? context.tr('gvOpenTerm') : f.format(a.termEnd!)}',
                    if (a.phone != null && a.phone!.isNotEmpty) a.phone!,
                  ].join(' · '),
                ),
                isThreeLine: false,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GovStatusChip(a.phase(now)),
                    if (a.isCurrent)
                      PopupMenuButton<String>(
                        onSelected: (v) => v == 'edit' ? _edit(a) : _end(a, v),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(context.tr('gvEditTerm')),
                          ),
                          if (a.status == 'suspended')
                            PopupMenuItem(
                              value: 'active',
                              child: Text(context.tr('gvEnd_active')),
                            )
                          else
                            PopupMenuItem(
                              value: 'suspended',
                              child: Text(context.tr('gvEnd_suspended')),
                            ),
                          PopupMenuItem(
                            value: 'term_completed',
                            child: Text(context.tr('gvEnd_term_completed')),
                          ),
                          PopupMenuItem(
                            value: 'resigned',
                            child: Text(context.tr('gvEnd_resigned')),
                          ),
                          PopupMenuItem(
                            value: 'removed',
                            child: Text(context.tr('gvEnd_removed')),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pager() {
    final total = _list?.total ?? 0;
    if (total <= _size) return const SizedBox.shrink();
    final pages = (total + _size - 1) ~/ _size;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          onPressed: _page > 0
              ? () {
                  _page--;
                  _load();
                }
              : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Text('${_page + 1} / $pages'),
        IconButton(
          onPressed: _page + 1 < pages
              ? () {
                  _page++;
                  _load();
                }
              : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

/// Add an appointment, or change the terms of one. The member is chosen from
/// the choir's existing members; nothing about them is copied.
class AppointmentDialog extends StatefulWidget {
  const AppointmentDialog({
    super.key,
    required this.ctx,
    required this.body,
    required this.current,
    this.committeeId,
    this.position,
    this.existing,
    this.electionId,
  });

  final GovCtx ctx;
  final String body;
  final String? committeeId;
  final List<GovAppointment> current;
  final GovPosition? position;
  final GovAppointment? existing;
  final String? electionId;

  @override
  State<AppointmentDialog> createState() => _AppointmentDialogState();
}

class _AppointmentDialogState extends State<AppointmentDialog> {
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  GovMember? _member;
  String? _positionId;
  String _type = 'appointment';
  DateTime? _appointed = DateTime.now();
  DateTime? _start = DateTime.now();
  DateTime? _end;
  String? _error;
  bool _saving = false;

  GovCtx get c => widget.ctx;
  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _positionId = e?.positionId ?? widget.position?.id;
    if (e != null) {
      _member = c.byId[e.memberId];
      _type = e.type;
      _appointed = e.appointedOn;
      _start = e.termStart;
      _end = e.termEnd;
      _reference.text = e.reference ?? '';
      _notes.text = e.notes ?? '';
    }
  }

  @override
  void dispose() {
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<DateTime?> _date(DateTime? initial) => showDatePicker(
    context: context,
    initialDate: initial ?? DateTime.now(),
    firstDate: DateTime(1990),
    lastDate: DateTime(2100),
  );

  Future<void> _save() async {
    final positions = c.positionsOf(widget.body);
    final position = positions.where((p) => p.id == _positionId).firstOrNull;
    if (_editing) {
      if (_end != null && _start != null && _end!.isBefore(_start!)) {
        setState(() => _error = context.tr('gvTermEndBefore'));
        return;
      }
      setState(() => _saving = true);
      final err = await c.service.updateAppointment(
        widget.existing!.id,
        termStart: _start,
        termEnd: _end,
        clearTermEnd: _end == null,
        reference: _reference.text,
        notes: _notes.text,
        type: _type,
      );
      if (!mounted) return;
      if (err != null) {
        setState(() {
          _saving = false;
          _error = err;
        });
        return;
      }
      Navigator.pop(context, true);
      return;
    }
    final problem = appointmentProblem(
      memberId: _member?.id,
      positionId: _positionId,
      appointedOn: _appointed,
      termStart: _start,
      termEnd: _end,
      current: widget.current,
      position: position,
      committeeId: widget.committeeId,
    );
    if (problem != null) {
      setState(() => _error = context.tr(problem));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await c.service.addAppointment(
      choirId: c.choirId,
      body: widget.body,
      positionId: _positionId!,
      memberId: _member!.id,
      appointedOn: _appointed!,
      termStart: _start!,
      termEnd: _end,
      committeeId: widget.committeeId,
      type: _type,
      reference: _reference.text,
      notes: _notes.text,
      electionId: widget.electionId,
      createdBy: c.me,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y');
    final positions = c
        .positionsOf(widget.body)
        .where((p) => p.active)
        .toList();
    Widget dateButton(
      String key,
      DateTime? value,
      ValueChanged<DateTime?> set, {
      bool clear = false,
    }) => OutlinedButton.icon(
      onPressed: () async {
        final d = await _date(value);
        if (d != null) setState(() => set(d));
      },
      onLongPress: clear ? () => setState(() => set(null)) : null,
      icon: const Icon(Icons.event, size: 18),
      label: Text(
        '${context.tr(key)}: ${value == null ? '—' : f.format(value)}',
      ),
    );
    return AlertDialog(
      title: Text(
        context.tr(
          _editing
              ? 'gvEditTerm'
              : (widget.body == 'board'
                    ? 'gvAddBoardMember'
                    : widget.body == 'office'
                    ? 'gvAssignOffice'
                    : 'gvAddCommitteeMember'),
        ),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_editing)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(widget.existing!.name),
                  subtitle: Text(widget.existing!.position(swahili: c.swahili)),
                )
              else ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final m = await pickGovMember(context, c.members);
                    if (m != null) setState(() => _member = m);
                  },
                  icon: const Icon(Icons.person_search, size: 18),
                  label: Text(
                    _member == null
                        ? context.tr('gvPickMember')
                        : '${_member!.name} (${_member!.number})',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _positionId,
                  decoration: InputDecoration(
                    labelText: context.tr('gvPosition'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final p in positions)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(p.label(swahili: c.swahili)),
                      ),
                  ],
                  onChanged: (v) => setState(() => _positionId = v),
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _type,
                decoration: InputDecoration(
                  labelText: context.tr('gvAppointmentType'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  for (final t in const [
                    'appointment',
                    'election',
                    'co_option',
                    'acting',
                  ])
                    DropdownMenuItem(
                      value: t,
                      child: Text(context.tr('gvType_$t')),
                    ),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'appointment'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!_editing)
                    dateButton(
                      'gvAppointedOn',
                      _appointed,
                      (d) => _appointed = d,
                    ),
                  dateButton('gvTermStart', _start, (d) => _start = d),
                  dateButton('gvTermEnd', _end, (d) => _end = d, clear: true),
                ],
              ),
              Text(
                context.tr('gvTermEndHelp'),
                style: TextStyle(fontSize: 11, color: Dash.mute),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reference,
                decoration: InputDecoration(
                  labelText: context.tr('gvReference'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: context.tr('gvNotes'),
                  border: const OutlineInputBorder(),
                  isDense: true,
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
}
