import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';

/// A member's governance profile: every seat they have held (board, office
/// bearer, committee) with its term and how it ended, their attendance at
/// governance meetings, the decisions they are responsible for, and the
/// changes recorded about their appointments. Details about the person come
/// from the member record; nothing about them is copied here.
class GovProfileScreen extends StatefulWidget {
  const GovProfileScreen({
    super.key,
    required this.ctx,
    required this.memberId,
    required this.name,
  });

  final GovCtx ctx;
  final String memberId;
  final String name;

  @override
  State<GovProfileScreen> createState() => _GovProfileScreenState();
}

class _GovProfileScreenState extends State<GovProfileScreen> {
  List<GovAppointment> _seats = [];
  List<MeetingMark> _marks = [];
  List<BoardMeeting> _meetings = [];
  List<BoardResolution> _decisions = [];
  List<GovChange> _history = [];
  GovAppointment? _contact;
  bool _loading = true;
  String? _error;

  GovCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final page = await c.service.appointments(
        c.choirId,
        scope: 'all',
        memberId: widget.memberId,
        limit: 100,
      );
      final marks = (await c.service.choirMarks(
        c.choirId,
      )).where((m) => m.memberId == widget.memberId).toList();
      final gs = GovernanceService();
      final meetings = await gs.meetings(c.choirId);
      final resolutions = await gs.resolutions(c.choirId);
      final userId = c.byId[widget.memberId]?.userId;
      if (!mounted) return;
      setState(() {
        _seats = page.rows;
        _contact = page.rows
            .where((a) => a.phone != null || a.email != null)
            .firstOrNull;
        _marks = marks;
        _meetings = meetings;
        _decisions = [
          for (final r in resolutions)
            if (userId != null && r.responsibleId == userId) r,
        ];
        _loading = false;
      });
      // The audit rows are keyed by appointment id: fetch them per seat.
      final more = <GovChange>[];
      for (final a in page.rows) {
        more.addAll(await c.service.changesFor('appointment', a.id));
      }
      if (mounted)
        setState(() => _history = more..sort((a, b) => b.at.compareTo(a.at)));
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
    final now = DateTime.now();
    final counts = meetingCounts(_marks);
    final member = c.byId[widget.memberId];
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(widget.name),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? GovMessage(
              icon: Icons.error_outline,
              title: context.tr('gvLoadFailed'),
              body: _error!,
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GovBox(
                  title: context.tr('gvPersonal'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (member != null && member.number.isNotEmpty)
                        Text('${context.tr('mdMemberId')}: ${member.number}'),
                      if (_contact?.phone != null)
                        Text('${context.tr('phone')}: ${_contact!.phone}'),
                      if (_contact?.email != null)
                        Text('${context.tr('email')}: ${_contact!.email}'),
                    ],
                  ),
                ),
                GovBox(
                  title: context.tr('gvSeatsHeld'),
                  child: _seats.isEmpty
                      ? Text(
                          context.tr('gvNoAppointments'),
                          style: const TextStyle(color: Dash.mute),
                        )
                      : Column(
                          children: [
                            for (final a in _seats)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  '${context.tr('gvBody_${a.body}')} · ${a.position(swahili: c.swahili)}'
                                  '${a.committeeName == null ? '' : ' · ${a.committeeName}'}',
                                ),
                                subtitle: Text(
                                  [
                                    '${f.format(a.termStart)} → ${a.termEnd == null ? context.tr('gvOpenTerm') : f.format(a.termEnd!)}',
                                    context.tr('gvType_${a.type}'),
                                    if (a.endedOn != null)
                                      '${context.tr('gvEndedOn')}: ${f.format(a.endedOn!)}',
                                    if ((a.endReason ?? '').isNotEmpty)
                                      a.endReason!,
                                    if ((a.reference ?? '').isNotEmpty)
                                      '#${a.reference}',
                                  ].join(' · '),
                                ),
                                trailing: GovStatusChip(a.phase(now)),
                              ),
                          ],
                        ),
                ),
                GovBox(
                  title: context.tr('gvMeetingAttendance'),
                  child: _marks.isEmpty
                      ? Text(
                          context.tr('gvNoAttendanceYet'),
                          style: const TextStyle(color: Dash.mute),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 16,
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
                            const SizedBox(height: 6),
                            for (final m in _marks.where(
                              (m) => m.status != 'invited',
                            ))
                              Builder(
                                builder: (_) {
                                  final meeting = _meetings
                                      .where((x) => x.id == m.meetingId)
                                      .firstOrNull;
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(meeting?.title ?? ''),
                                    subtitle: Text(
                                      meeting == null
                                          ? ''
                                          : f.format(meeting.heldAt),
                                    ),
                                    trailing: Text(
                                      context.tr(
                                        'at${m.status[0].toUpperCase()}${m.status.substring(1)}',
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                ),
                GovBox(
                  title: context.tr('gvDecisionsResponsible'),
                  child: _decisions.isEmpty
                      ? Text(
                          context.tr('gvNoDecisions'),
                          style: const TextStyle(color: Dash.mute),
                        )
                      : Column(
                          children: [
                            for (final r in _decisions)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  '${r.resolutionNo == null ? '' : '${r.resolutionNo} · '}${r.title}',
                                ),
                                trailing: Text(
                                  context.tr('gvRes_${r.status.value}'),
                                ),
                              ),
                          ],
                        ),
                ),
                GovBox(
                  title: context.tr('gvAppointmentHistory'),
                  child: _history.isEmpty
                      ? Text(
                          context.tr('gvNoHistory'),
                          style: const TextStyle(color: Dash.mute),
                        )
                      : Column(
                          children: [
                            for (final h in _history)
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
            ),
    );
  }
}

/// One line of history in words.
String govChangeText(BuildContext context, GovChange h) {
  String v(String? s) => (s == null || s.isEmpty) ? '—' : s;
  final what = context.tr('gvEntity_${h.entity}');
  final action = context.tr('gvAction_${h.action}');
  if (h.oldValue == null && h.newValue == null) {
    return '$what: $action${(h.note ?? '').isEmpty ? '' : ' · ${h.note}'}';
  }
  if (h.oldValue == null) {
    return '$what: $action → ${v(h.newValue)}${(h.note ?? '').isEmpty ? '' : ' · ${h.note}'}';
  }
  return '$what: $action ${v(h.oldValue)} → ${v(h.newValue)}${(h.note ?? '').isEmpty ? '' : ' · ${h.note}'}';
}
