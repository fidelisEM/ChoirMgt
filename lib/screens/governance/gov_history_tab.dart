import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';
import 'gov_profile_screen.dart';

/// Governance history: everyone who has left a seat, with how and when, and
/// every recorded change. Filter by year, position, committee or member.
/// Nothing here is ever deleted; it stays after a person leaves the choir.
class GovHistoryTab extends StatefulWidget {
  const GovHistoryTab({super.key, required this.ctx});

  final GovCtx ctx;

  @override
  State<GovHistoryTab> createState() => _GovHistoryTabState();
}

class _GovHistoryTabState extends State<GovHistoryTab> {
  int? _year;
  String? _body;
  String? _positionId;
  String? _committeeId;
  String? _memberId;
  GovPage? _ended;
  List<GovChange> _changes = [];
  bool _loading = true;
  String? _error;

  GovCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final from = _year == null ? null : DateTime(_year!);
      final to = _year == null ? null : DateTime(_year!, 12, 31);
      final ended = await c.service.appointments(
        c.choirId,
        body: _body,
        committeeId: _committeeId,
        scope: 'former',
        positionId: _positionId,
        memberId: _memberId,
        from: from,
        to: to,
        limit: 100,
      );
      final changes = await c.service.changes(
        c.choirId,
        year: _year,
        limit: 100,
      );
      if (!mounted) return;
      setState(() {
        _ended = ended;
        _changes = changes;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y');
    final year = DateTime.now().year;
    InputDecoration deco(String l) => InputDecoration(
      labelText: l,
      isDense: true,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: AppColors.surface,
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 130,
                child: DropdownButtonFormField<int?>(
                  isExpanded: true,
                  initialValue: _year,
                  decoration: deco(context.tr('gvYear')),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(context.tr('mdAll')),
                    ),
                    for (var y = year; y >= year - 15; y--)
                      DropdownMenuItem(value: y, child: Text('$y')),
                  ],
                  onChanged: (v) {
                    _year = v;
                    _load();
                  },
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _body,
                  decoration: deco(context.tr('gvBodyLabel')),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(context.tr('mdAll')),
                    ),
                    for (final b in govBodies)
                      DropdownMenuItem(
                        value: b,
                        child: Text(context.tr('gvBody_$b')),
                      ),
                  ],
                  onChanged: (v) {
                    _body = v;
                    _positionId = null;
                    _load();
                  },
                ),
              ),
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _positionId,
                  decoration: deco(context.tr('gvPosition')),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(context.tr('mdAll')),
                    ),
                    for (final p in c.positions.where(
                      (p) => _body == null || p.body == _body,
                    ))
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(
                          '${p.label(swahili: c.swahili)} (${context.tr('gvBody_${p.body}')})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    _positionId = v;
                    _load();
                  },
                ),
              ),
              if (c.committees.isNotEmpty)
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _committeeId,
                    decoration: deco(context.tr('gvCommittee')),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(context.tr('mdAll')),
                      ),
                      for (final cm in c.committees)
                        DropdownMenuItem(value: cm.id, child: Text(cm.name)),
                    ],
                    onChanged: (v) {
                      _committeeId = v;
                      if (v != null) _body = 'committee';
                      _load();
                    },
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () async {
                  final m = await pickGovMember(context, c.members);
                  if (m != null) {
                    _memberId = m.id;
                    await _load();
                  }
                },
                icon: const Icon(Icons.person_search, size: 18),
                label: Text(
                  _memberId == null
                      ? context.tr('gvMemberFilter')
                      : c.byId[_memberId]?.name ?? '',
                ),
              ),
              if (_memberId != null ||
                  _year != null ||
                  _body != null ||
                  _positionId != null ||
                  _committeeId != null)
                TextButton.icon(
                  onPressed: () {
                    _year = _body = _positionId = _committeeId = _memberId =
                        null;
                    _load();
                  },
                  icon: const Icon(Icons.clear),
                  label: Text(context.tr('mdClear')),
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
          else ...[
            GovBox(
              title: '${context.tr('gvFormerHolders')} (${_ended?.total ?? 0})',
              child: (_ended?.rows ?? const []).isEmpty
                  ? Text(
                      context.tr('gvNoFormer'),
                      style: TextStyle(color: Dash.mute),
                    )
                  : Column(
                      children: [
                        for (final a in _ended!.rows)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => GovProfileScreen(
                                  ctx: c,
                                  memberId: a.memberId,
                                  name: a.name,
                                ),
                              ),
                            ),
                            title: Text(
                              '${a.name} · ${a.position(swahili: c.swahili)}',
                            ),
                            subtitle: Text(
                              [
                                context.tr('gvBody_${a.body}'),
                                if (a.committeeName != null) a.committeeName!,
                                '${f.format(a.termStart)} → ${a.endedOn == null ? '' : f.format(a.endedOn!)}',
                                if ((a.endReason ?? '').isNotEmpty)
                                  a.endReason!,
                              ].join(' · '),
                            ),
                            trailing: GovStatusChip(a.status),
                          ),
                      ],
                    ),
            ),
            GovBox(
              title: context.tr('gvChanges'),
              child: _changes.isEmpty
                  ? Text(
                      context.tr('gvNoHistory'),
                      style: TextStyle(color: Dash.mute),
                    )
                  : Column(
                      children: [
                        for (final h in _changes)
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
          ],
        ],
      ),
    );
  }
}
