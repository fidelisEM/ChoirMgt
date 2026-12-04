import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_appointments_tab.dart';
import 'gov_common.dart';

/// Records of elections and appointments: when, for which body, who was
/// nominated, the outcome, and the appointments that followed. This keeps
/// the official record; it is not an electronic voting system.
class GovElectionsTab extends StatefulWidget {
  const GovElectionsTab({super.key, required this.ctx});

  final GovCtx ctx;

  @override
  State<GovElectionsTab> createState() => _GovElectionsTabState();
}

class _GovElectionsTabState extends State<GovElectionsTab> {
  List<GovElection> _items = [];
  bool _loading = true;

  GovCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await c.service.elections(c.choirId);
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
    }
  }

  Future<void> _edit([GovElection? e]) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _ElectionDialog(ctx: c, election: e),
    );
    if (done == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add, size: 18),
              label: Text(context.tr('gvRecordElection')),
              style: FilledButton.styleFrom(backgroundColor: Dash.navy),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_items.isEmpty)
            GovMessage(
              icon: Icons.how_to_vote_outlined,
              title: context.tr('gvNoElections'),
              body: context.tr('gvNoElectionsBody'),
            )
          else
            for (final e in _items)
              Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => GovElectionScreen(ctx: c, election: e),
                      ),
                    );
                    await _load();
                  },
                  title: Text(
                    e.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      context.tr('gvElectionKind_${e.kind}'),
                      context.tr('gvBody_${e.body}'),
                      if (e.committeeId != null) c.committeeName(e.committeeId),
                      f.format(e.heldOn),
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  trailing: IconButton(
                    tooltip: context.tr('gvEdit'),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => _edit(e),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ElectionDialog extends StatefulWidget {
  const _ElectionDialog({required this.ctx, this.election});

  final GovCtx ctx;
  final GovElection? election;

  @override
  State<_ElectionDialog> createState() => _ElectionDialogState();
}

class _ElectionDialogState extends State<_ElectionDialog> {
  late final _title = TextEditingController(text: widget.election?.title ?? '');
  late final _outcome = TextEditingController(
    text: widget.election?.outcome ?? '',
  );
  late final _notes = TextEditingController(text: widget.election?.notes ?? '');
  late String _kind = widget.election?.kind ?? 'election';
  late String _body = widget.election?.body ?? 'board';
  late String? _committee = widget.election?.committeeId;
  late DateTime _date = widget.election?.heldOn ?? DateTime.now();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _outcome.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = context.tr('gvNameRequired'));
      return;
    }
    if (_body == 'committee' && _committee == null) {
      setState(() => _error = context.tr('gvPickCommittee'));
      return;
    }
    setState(() => _saving = true);
    final c = widget.ctx;
    final err = await c.service.saveElection(
      id: widget.election?.id,
      choirId: c.choirId,
      kind: _kind,
      title: _title.text,
      body: _body,
      heldOn: _date,
      committeeId: _committee,
      outcome: _outcome.text,
      notes: _notes.text,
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
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('gvRecordElection')),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.tr('evTitle'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _kind,
              decoration: InputDecoration(
                labelText: context.tr('gvRecordKind'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final k in const ['election', 'appointment'])
                  DropdownMenuItem(
                    value: k,
                    child: Text(context.tr('gvElectionKind_$k')),
                  ),
              ],
              onChanged: (v) => setState(() => _kind = v ?? 'election'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _body,
              decoration: InputDecoration(
                labelText: context.tr('gvBodyLabel'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final b in govBodies)
                  DropdownMenuItem(
                    value: b,
                    child: Text(context.tr('gvBody_$b')),
                  ),
              ],
              onChanged: (v) => setState(() => _body = v ?? 'board'),
            ),
            if (_body == 'committee') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _committee,
                decoration: InputDecoration(
                  labelText: context.tr('gvCommittee'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final cm in widget.ctx.committees)
                    DropdownMenuItem(value: cm.id, child: Text(cm.name)),
                ],
                onChanged: (v) => setState(() => _committee = v),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(1990),
                  lastDate: DateTime(2100),
                );
                if (d != null) setState(() => _date = d);
              },
              icon: const Icon(Icons.event, size: 18),
              label: Text(
                '${context.tr('gvHeldOn')}: ${DateFormat('d MMM y').format(_date)}',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _outcome,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('gvOutcome'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('gvNotes'),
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

/// One election: its nominations and the appointments that followed.
class GovElectionScreen extends StatefulWidget {
  const GovElectionScreen({
    super.key,
    required this.ctx,
    required this.election,
  });

  final GovCtx ctx;
  final GovElection election;

  @override
  State<GovElectionScreen> createState() => _GovElectionScreenState();
}

class _GovElectionScreenState extends State<GovElectionScreen> {
  List<GovNomination> _noms = [];
  List<GovAppointment> _current = [];
  bool _loading = true;

  GovCtx get c => widget.ctx;
  GovElection get e => widget.election;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final noms = await c.service.nominations(e.id);
    List<GovAppointment> current = [];
    try {
      current = await c.service.allAppointments(
        c.choirId,
        body: e.body,
        committeeId: e.committeeId,
        scope: 'current',
      );
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _noms = noms;
      _current = current;
      _loading = false;
    });
  }

  Future<void> _nominate() async {
    final member = await pickGovMember(context, c.members);
    if (member == null || !mounted) return;
    final positions = c.positionsOf(e.body).where((p) => p.active).toList();
    final position = await showDialog<GovPosition>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text(d.tr('gvPosition')),
        children: [
          for (final p in positions)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(d, p),
              child: Text(p.label(swahili: c.swahili)),
            ),
        ],
      ),
    );
    if (position == null) return;
    final err = await c.service.addNomination(
      electionId: e.id,
      memberId: member.id,
      positionId: position.id,
    );
    if (!mounted) return;
    if (err != null) {
      c.toast(
        context,
        err.contains('duplicate') ? context.tr('gvAlreadyNominated') : err,
        error: true,
      );
    }
    await _load();
  }

  Future<void> _outcome(GovNomination n, String outcome) async {
    final err = await c.service.setNomination(n.id, outcome, votes: n.votes);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _appoint() async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => AppointmentDialog(
        ctx: c,
        body: e.body,
        committeeId: e.committeeId,
        current: _current,
        electionId: e.id,
      ),
    );
    if (done == true) {
      await c.reload();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y');
    final posName = {
      for (final p in c.positions) p.id: p.label(swahili: c.swahili),
    };
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(e.title),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GovBox(
                  title: context.tr('gvElectionDetails'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.tr('gvElectionKind_${e.kind}')} · ${context.tr('gvBody_${e.body}')}'
                        '${e.committeeId == null ? '' : ' · ${c.committeeName(e.committeeId)}'}',
                      ),
                      Text(f.format(e.heldOn)),
                      if (e.outcome.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('${context.tr('gvOutcome')}: ${e.outcome}'),
                      ],
                      if (e.notes.isNotEmpty) Text(e.notes),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _appoint,
                        icon: const Icon(Icons.person_add_alt, size: 18),
                        label: Text(context.tr('gvRecordAppointment')),
                      ),
                    ],
                  ),
                ),
                GovBox(
                  title: context.tr('gvNominations'),
                  action: TextButton(
                    onPressed: _nominate,
                    child: Text(context.tr('gvNominate')),
                  ),
                  child: _noms.isEmpty
                      ? Text(
                          context.tr('gvNoNominations'),
                          style: const TextStyle(color: Dash.mute),
                        )
                      : Column(
                          children: [
                            for (final n in _noms)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(c.byId[n.memberId]?.name ?? '—'),
                                subtitle: Text(posName[n.positionId] ?? ''),
                                trailing: DropdownButton<String>(
                                  value: n.outcome,
                                  underline: const SizedBox.shrink(),
                                  items: [
                                    for (final o in const [
                                      'nominated',
                                      'elected',
                                      'not_elected',
                                      'withdrew',
                                    ])
                                      DropdownMenuItem(
                                        value: o,
                                        child: Text(context.tr('gvNom_$o')),
                                      ),
                                  ],
                                  onChanged: (v) => v == null || v == n.outcome
                                      ? null
                                      : _outcome(n, v),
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
