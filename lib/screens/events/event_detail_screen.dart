import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../utils/attendance_figures.dart';
import '../../utils/event_directory.dart';
import '../../services/attendance_service.dart';
import '../../services/event_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/event_helpers.dart';
import '../../utils/event_ui.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../attendance/session_detail_screen.dart';
import 'event_form_screen.dart';
import 'event_report_screen.dart';
import '../../widgets/ui_kit.dart';
import 'event_songs_card.dart';

/// One event: the details, the member's response, and for organizers the
/// responses, editing, cancelling and the attendance session.
class EventDetailScreen extends StatefulWidget {
  const EventDetailScreen({super.key, required this.event});

  final EventModel event;

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _service = EventService();
  late EventModel _event = widget.event;
  EventRsvp? _mine;
  List<EventRsvp> _all = [];
  RegistrationSummary _counts = const RegistrationSummary(
    going: 0,
    waitlisted: 0,
    notGoing: 0,
    maybe: 0,
  );
  List<EventCategory> _categories = [];
  AttendanceCounts? _attendanceCounts;
  List<EventChange> _history = [];
  bool _loading = true;
  bool _busy = false;

  String get _userId => context.read<AuthController>().currentUser?.id ?? '';

  /// Mirrors the database rule (can_organize_event).
  bool get _canOrganize {
    final perms = context.read<MyChoirPermissions>();
    final choir = _event.choirId;
    return perms.can(ChoirPermission.manageEvents, choir) ||
        (_event.category?.isRehearsal == true &&
            perms.can(ChoirPermission.manageRehearsals, choir)) ||
        (_event.createdBy == _userId &&
            perms.can(ChoirPermission.manageCommitteeEvents, choir));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _canSeeAttendance {
    final perms = context.read<MyChoirPermissions>();
    final choir = _event.choirId;
    return _canOrganize ||
        perms.can(ChoirPermission.takeAttendance, choir) ||
        perms.can(ChoirPermission.viewReports, choir);
  }

  Future<void> _load() async {
    final fresh = await _service.one(_event.id);
    final rsvps = await _service.rsvps(_event.id);
    final counts = await _service.counts(
      _event.id,
      capacity: (fresh ?? _event).capacity,
    );
    final categories = await _service.categories(_event.choirId);
    if (!mounted) return;
    final session = (fresh ?? _event).attendanceSessionId;
    AttendanceCounts? attendance;
    if (session != null && _canSeeAttendance) {
      final marks = await _service.attendanceByUser(session);
      var c = const AttendanceCounts();
      for (final status in marks.values) {
        c =
            c +
            AttendanceCounts(
              present: status == 'present' ? 1 : 0,
              late: status == 'late' ? 1 : 0,
              absent: status == 'absent' ? 1 : 0,
              excused: status == 'excused' ? 1 : 0,
            );
      }
      attendance = c;
    }
    final history = _canOrganize
        ? await _service.history(_event.id)
        : const <EventChange>[];
    if (!mounted) return;
    setState(() {
      _attendanceCounts = attendance;
      _history = history;
      if (fresh != null) _event = fresh;
      _all = rsvps;
      _mine = rsvps.where((r) => r.userId == _userId).firstOrNull;
      _counts = counts;
      _categories = categories;
      _loading = false;
    });
  }

  Future<void> _respond(RsvpResponse response) async {
    setState(() => _busy = true);
    final error = await _service.respond(
      eventId: _event.id,
      userId: _userId,
      response: response,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error == null) {
      Helpers.showSuccessSnackbar(context.tr('evResponseSaved'));
    } else {
      Helpers.showErrorSnackbar(error);
    }
    await _load();
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventFormScreen(
          choirId: _event.choirId,
          categories: _categories,
          event: _event,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('evCancelEvent')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('evCancelConfirm')),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              decoration: InputDecoration(
                hintText: context.tr('evCancelReason'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('evCancelEvent')),
          ),
        ],
      ),
    );
    final text = reason.text;
    reason.dispose();
    if (ok != true) return;
    final done = await _service.cancel(_event.id, text);
    if (!mounted) return;
    if (!done) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('evDeleteEvent')),
        content: Text(context.tr('evDeleteConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('evDeleteEvent')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await _service.delete(_event.id);
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop();
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  Future<void> _attendance() async {
    final me = _userId;
    setState(() => _busy = true);
    AttendanceSessionModel? session;
    if (_event.attendanceSessionId != null) {
      final sessions = await AttendanceService().getSessions(_event.choirId);
      session = sessions
          .where((s) => s.id == _event.attendanceSessionId)
          .firstOrNull;
    } else {
      session = await _service.createAttendanceSession(_event, leaderId: me);
      if (session != null && mounted) {
        Helpers.showSuccessSnackbar(context.tr('evAttendanceCreated'));
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (session == null) {
      Helpers.showErrorSnackbar(context.tr('evAttendanceFailed'));
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionDetailScreen(session: session!),
      ),
    );
    await _load();
  }

  /// Only a draft or an upcoming event nobody has answered can be deleted;
  /// anything with history is cancelled instead (the database enforces it).
  bool get _canDelete =>
      !_event.isCancelled &&
      !_event.isPast(DateTime.now()) &&
      _event.attendanceSessionId == null &&
      _all.isEmpty;

  @override
  Widget build(BuildContext context) {
    final color = colorFromHex(_event.category?.color ?? '#94A3B8');
    final state = registrationState(_event, DateTime.now());
    final past = _event.isPast(DateTime.now());
    final canRespond =
        state == RegistrationState.open && !past && !_event.isDraft;

    return Scaffold(
      appBar: AppBar(
        title: Text(_event.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_canOrganize && !_loading)
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'edit':
                    _edit();
                  case 'cancel':
                    _cancel();
                  case 'delete':
                    _delete();
                  case 'attendance':
                    _attendance();
                  case 'report':
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EventReportScreen(event: _event),
                      ),
                    );
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(context.tr('evEditEvent')),
                ),
                PopupMenuItem(
                  value: 'attendance',
                  child: Text(
                    _event.attendanceSessionId == null
                        ? context.tr('evCreateAttendance')
                        : context.tr('evOpenAttendance'),
                  ),
                ),
                PopupMenuItem(
                  value: 'report',
                  child: Text(context.tr('evReport')),
                ),
                if (!_event.isCancelled)
                  PopupMenuItem(
                    value: 'cancel',
                    child: Text(context.tr('evCancelEvent')),
                  ),
                if (_canDelete)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(context.tr('evDeleteEvent')),
                  ),
              ],
            ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_event.isCancelled)
                        _Banner(
                          context.tr('evCancelled') +
                              ((_event.cancelledReason ?? '').isEmpty
                                  ? ''
                                  : ': ${_event.cancelledReason}'),
                          AppColors.error,
                        ),
                      HeroHeader(
                        icon: Icons.event_rounded,
                        title: _event.title,
                        subtitle: eventWhen(_event),
                        colors: [color, color.withValues(alpha: 0.7)],
                        stats: [
                          if (_event.registrationRequired)
                            HeroStat('${_counts.going}', context.tr('evGoing')),
                          if (_event.capacity != null)
                            HeroStat(
                              '${_counts.spacesLeft ?? 0}',
                              context.tr('evSpaces'),
                            ),
                          if (_event.registrationRequired)
                            HeroStat(
                              '${_counts.waitlisted}',
                              context.tr('evWaitingList'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: _card(border: color),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_event.category != null)
                              Text(
                                _event.category!.name,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            const SizedBox(height: 6),
                            _Info(Icons.schedule, eventWhen(_event)),
                            if (_event.venue.isNotEmpty)
                              _Info(Icons.place_outlined, _event.venue),
                            if (_event.address.isNotEmpty)
                              _Info(Icons.map_outlined, _event.address),
                            if (_event.organizerName.isNotEmpty)
                              _Info(
                                Icons.badge_outlined,
                                '${context.tr('evOrganizer')}: ${_event.organizerName}',
                              ),
                            if (_event.contact.isNotEmpty)
                              _Info(
                                Icons.contact_phone_outlined,
                                '${context.tr('evContact')}: ${_event.contact}',
                              ),
                            if (_event.seriesId != null)
                              _Info(Icons.repeat, context.tr('evSeries')),
                            if (_event.description.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(_event.description),
                            ],
                            for (final link in _event.links)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: InkWell(
                                  onTap: () => launchUrl(
                                    Uri.parse(link.url),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.attach_file, size: 18),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          link.title,
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      EventSongsCard(
                        eventId: _event.id,
                        choirId: _event.choirId,
                        canManage: _canOrganize,
                      ),
                      if (_event.registrationRequired &&
                          !_event.isCancelled) ...[
                        const SizedBox(height: 16),
                        _registration(context, canRespond, state),
                      ],
                      if (_canOrganize && _all.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _responses(context),
                      ],
                      if (_canSeeAttendance && !_event.isDraft) ...[
                        const SizedBox(height: 16),
                        _attendanceCard(context),
                      ],
                      if (_canOrganize && _history.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _historyCard(context),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _attendanceCard(BuildContext context) {
    final c = _attendanceCounts;
    Widget stat(String key, Object n, Color color) => Column(
      children: [
        Text(
          '$n',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(context.tr(key), style: const TextStyle(fontSize: 12)),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('attendance'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (c == null)
            Text(
              context.tr(
                _event.attendanceSessionId == null
                    ? 'evNoAttendanceYet'
                    : 'evAttendanceEmpty',
              ),
              style: const TextStyle(color: AppColors.gray500),
            )
          else ...[
            Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                stat('atPresent', c.present, AppColors.success),
                stat('atLate', c.late, AppColors.warning),
                stat('atAbsent', c.absent, AppColors.error),
                stat('atExcused', c.excused, AppColors.primary),
                stat(
                  'atRate',
                  c.rate == null ? '—' : '${c.rate!.toStringAsFixed(1)}%',
                  AppColors.gray800,
                ),
              ],
            ),
          ],
          if (_canOrganize || _event.attendanceSessionId != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _attendance,
              icon: const Icon(Icons.how_to_reg_outlined),
              label: Text(
                _event.attendanceSessionId == null
                    ? context.tr('evCreateAttendance')
                    : context.tr('evOpenAttendance'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _historyCard(BuildContext context) {
    final f = DateFormat('d MMM y, HH:mm');
    String show(String field, String? v) {
      if (v == null || v.isEmpty) return '—';
      final d = DateTime.tryParse(v);
      if (d != null && (field.endsWith('_at') || field.endsWith('deadline'))) {
        return f.format(d.toLocal());
      }
      if (field == 'status') return v;
      return v;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('evHistory'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(height: 8),
          for (final c in _history)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${context.tr('evField_${c.field}')}: '
                    '${show(c.field, c.oldValue)} → ${show(c.field, c.newValue)}',
                  ),
                  Text(
                    '${f.format(c.at)}${c.by == null || c.by!.isEmpty ? '' : ' · ${c.by}'}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.gray500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _registration(
    BuildContext context,
    bool canRespond,
    RegistrationState state,
  ) {
    final mine = _mine;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('evRegistration'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (_event.registrationDeadline != null)
            Text(
              '${context.tr('evDeadlineOn')}: ${DateFormat('EEE d MMM yyyy, HH:mm').format(_event.registrationDeadline!)}',
              style: const TextStyle(color: AppColors.gray500),
            ),
          if (_event.capacity != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _counts.isFull
                    ? context.tr('evFull')
                    : '${_counts.spacesLeft} ${context.tr('evSpaces')} (${_counts.going}/${_event.capacity})',
                style: TextStyle(
                  color: _counts.isFull ? AppColors.warning : AppColors.gray500,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (state == RegistrationState.closed)
            Text(
              context.tr('evClosed'),
              style: const TextStyle(color: AppColors.error),
            ),
          if (mine == null && canRespond)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(context.tr('evNoResponse')),
            ),
          if (mine != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                mine.waitlisted
                    ? context.tr('evWaitlisted')
                    : '${context.tr('evYourResponse')}: ${rsvpLabel(context, mine.response)}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: mine.waitlisted
                      ? AppColors.warning
                      : rsvpColor(mine.response),
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in RsvpResponse.values)
                ChoiceChip(
                  label: Text(rsvpLabel(context, r)),
                  selected: mine?.response == r,
                  selectedColor: rsvpColor(r).withValues(alpha: 0.2),
                  onSelected: canRespond && !_busy ? (_) => _respond(r) : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _responses(BuildContext context) {
    final summary = RegistrationSummary.from(_all, capacity: _event.capacity);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('evResponses'),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('${context.tr('evGoing')}: ${summary.going}'),
              Text('${context.tr('evWaitingList')}: ${summary.waitlisted}'),
              Text('${context.tr('evMaybe')}: ${summary.maybe}'),
              Text('${context.tr('evNotGoing')}: ${summary.notGoing}'),
            ],
          ),
          const Divider(),
          for (final r in _all)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(r.userName.isEmpty ? r.userEmail : r.userName),
              trailing: Text(
                r.waitlisted
                    ? context.tr('evWaitingList')
                    : rsvpLabel(context, r.response),
                style: TextStyle(
                  color: r.waitlisted
                      ? AppColors.warning
                      : rsvpColor(r.response),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

BoxDecoration _card({Color? border}) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  border: border == null
      ? null
      : Border(left: BorderSide(color: border, width: 4)),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ],
);

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.gray500),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    ),
  );
}
