import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/event_service.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/event_helpers.dart';
import '../../widgets/page_column.dart';

/// Registration compared with who actually came. Going is not attendance: a
/// member who said going and was not marked present or late is a no-show.
class EventReportScreen extends StatefulWidget {
  const EventReportScreen({super.key, required this.event});

  final EventModel event;

  @override
  State<EventReportScreen> createState() => _EventReportScreenState();
}

class _EventReportScreenState extends State<EventReportScreen> {
  bool _loading = true;
  List<EventRsvp> _rsvps = [];
  Map<String, String> _attendance = {};
  Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = EventService();
    final rsvps = await service.rsvps(widget.event.id);
    final sessionId = widget.event.attendanceSessionId;
    final attendance = sessionId == null
        ? <String, String>{}
        : await service.attendanceByUser(sessionId);
    final members = await MemberService().getChoirMembersWithUserInfo(
      widget.event.choirId,
    );
    final names = <String, String>{
      for (final m in members)
        (m['user_id'] ?? '') as String:
            (((m['users'] as Map?)?['full_name'] ?? '') as String).isEmpty
            ? (((m['users'] as Map?)?['email'] ?? '') as String)
            : ((m['users'] as Map)['full_name'] as String),
    };
    if (!mounted) return;
    setState(() {
      _rsvps = rsvps;
      _attendance = attendance;
      _names = names;
      _loading = false;
    });
  }

  String _name(String userId) =>
      _names[userId] ??
      _rsvps.where((r) => r.userId == userId).firstOrNull?.userName ??
      userId;

  @override
  Widget build(BuildContext context) {
    final hasAttendance = widget.event.attendanceSessionId != null;
    final summary = RegistrationSummary.from(
      _rsvps,
      capacity: widget.event.capacity,
    );
    final goingIds = [
      for (final r in _rsvps)
        if (r.response == RsvpResponse.going && !r.waitlisted) r.userId,
    ];
    final attended = {
      for (final e in _attendance.entries)
        if (e.value == 'present' || e.value == 'late') e.key,
    };
    final missing = noShows(
      goingUserIds: goingIds,
      attendanceByUser: _attendance,
    );
    final walkIns = attended.difference({for (final r in _rsvps) r.userId});
    final noReply = _names.keys
        .where((id) => !_rsvps.any((r) => r.userId == id))
        .toSet();

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('evReport'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      widget.event.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Block(
                      title: context.tr('evRegistration'),
                      rows: [
                        (context.tr('evRegistered'), '${summary.going}'),
                        if (widget.event.capacity != null)
                          (
                            context.tr('evCapacity'),
                            '${widget.event.capacity}',
                          ),
                        (context.tr('evWaitingList'), '${summary.waitlisted}'),
                        (context.tr('evMaybe'), '${summary.maybe}'),
                        (context.tr('evNotGoing'), '${summary.notGoing}'),
                        (context.tr('evNoReply'), '${noReply.length}'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!hasAttendance)
                      Text(
                        context.tr('evNoAttendanceYet'),
                        style: const TextStyle(color: AppColors.gray500),
                      )
                    else ...[
                      _Block(
                        title: context.tr('portalMyAttendance'),
                        rows: [
                          (context.tr('evAttended'), '${attended.length}'),
                          (context.tr('evNoShows'), '${missing.length}'),
                          (context.tr('evWalkIns'), '${walkIns.length}'),
                        ],
                      ),
                      if (missing.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _Names(
                          title: context.tr('evNoShows'),
                          names: missing.map(_name).toList()..sort(),
                        ),
                      ],
                      if (walkIns.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _Names(
                          title: context.tr('evWalkIns'),
                          names: walkIns.map(_name).toList()..sort(),
                        ),
                      ],
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.rows});

  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: _card(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    r.$1,
                    style: const TextStyle(color: AppColors.gray500),
                  ),
                ),
                Text(r.$2, style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Names extends StatelessWidget {
  const _Names({required this.title, required this.names});

  final String title;
  final List<String> names;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: _card(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        for (final n in names) Text(n),
      ],
    ),
  );
}

BoxDecoration _card() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ],
);
