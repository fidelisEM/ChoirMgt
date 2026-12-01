import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/attendance_controller.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/absence_reason.dart';
import '../../utils/app_translations.dart';
import '../../utils/attendance_marks.dart';
import '../../utils/logger.dart';
import '../../widgets/absence_reason_dialog.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// Take attendance for a rehearsal or service: one tap per person, a list
/// that stays in view, and a bar at the bottom with the progress and Save.
class TakeAttendanceScreen extends StatefulWidget {
  const TakeAttendanceScreen({super.key, this.sessionId, this.existingSession});
  final String? sessionId;
  final AttendanceSessionModel? existingSession;

  @override
  State<TakeAttendanceScreen> createState() => _TakeAttendanceScreenState();
}

/// One member as the list needs them.
class _Person {
  const _Person({
    required this.id,
    required this.userId,
    required this.name,
    required this.email,
    required this.registration,
  });

  final String id;
  final String userId;
  final String name;
  final String email;
  final String registration;
}

class _TakeAttendanceScreenState extends State<TakeAttendanceScreen> {
  final _searchController = TextEditingController();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  EventType _eventType = EventType.service;
  int _graceMinutes = 15;
  bool _detailsOpen = false;
  bool _onlyUnmarked = false;
  bool _loadingMembers = true;
  bool _saving = false;
  String? _loadError;

  List<_Person> _people = [];

  /// Notes already on the saved records, so editing does not erase them.
  Map<String, String?> _notes = {};
  AttendanceMarks _marks = AttendanceMarks(const []);

  /// Set once a new session has been created, so a second try after a failed
  /// save adds to that session instead of making another.
  String? _createdSessionId;

  AttendanceSessionModel? get _existing => widget.existingSession;
  bool get _isNewSession => _existing == null && widget.sessionId == null;

  @override
  void initState() {
    super.initState();
    final session = _existing;
    if (session != null) {
      _titleController.text = session.title;
      _descriptionController.text = session.description ?? '';
      _eventType = session.eventType;
      _graceMinutes = session.graceMinutes;
    } else {
      final now = DateTime.now();
      _titleController.text =
          '${context.tr('attDefaultSessionTitlePrefix')} ${now.day}/${now.month}/${now.year}';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMembers());
  }

  /// The members of the choir this session belongs to, read directly so the
  /// list is never another choir's.
  Future<void> _loadMembers() async {
    final choirId =
        _existing?.choirId ?? context.read<ChoirController>().selectedChoir?.id;
    if (choirId == null) {
      setState(() {
        _loadingMembers = false;
        _loadError = context.tr('attNoChoirSelectedError');
      });
      return;
    }

    setState(() {
      _loadingMembers = true;
      _loadError = null;
    });

    try {
      final rows = await MemberService().getChoirMembersWithUserInfo(choirId);
      final people = <_Person>[
        for (final m in rows)
          if ((m['status'] ?? 'active') == 'active')
            _Person(
              id: (m['id'] ?? '') as String,
              userId: (m['user_id'] ?? '') as String,
              name: _text(m['users'], 'full_name'),
              email: _text(m['users'], 'email'),
              registration: (m['registration_number'] ?? '') as String,
            ),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      final marks = AttendanceMarks([for (final p in people) p.id]);

      // Editing a session: start from what was recorded.
      final session = _existing;
      if (session != null) {
        final attendance = context.read<AttendanceController>();
        if (!await attendance.selectSession(session)) {
          throw attendance.errorMessage ?? 'Saved marks could not be read';
        }
        _notes = {
          for (final r in attendance.currentSessionRecords) r.memberId: r.notes,
        };
        for (final record in attendance.currentSessionRecords) {
          marks.set(
            record.memberId,
            record.status,
            reason: record.absenceReason,
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _people = people;
        _marks = marks;
        _loadingMembers = false;
      });
    } catch (e) {
      Logger.error('TakeAttendanceScreen - could not load members', e);
      if (!mounted) return;
      setState(() {
        _loadingMembers = false;
        _loadError = context.tr('attLoadMembersFailed');
      });
    }
  }

  static String _text(Object? map, String key) =>
      map is Map ? (map[key] ?? '').toString() : '';

  List<_Person> get _visible {
    final q = _searchController.text.trim().toLowerCase();
    return [
      for (final p in _people)
        if ((!_onlyUnmarked || _marks[p.id] == null) &&
            (q.isEmpty ||
                p.name.toLowerCase().contains(q) ||
                p.email.toLowerCase().contains(q) ||
                p.registration.toLowerCase().contains(q)))
          p,
    ];
  }

  Future<bool> _confirmUnmarked() async {
    final left = _marks.unmarked;
    if (left == 0) return true;
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('attUnmarkedTitle')),
        content: Text('$left ${context.tr('attUnmarkedBody')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('attGoBack')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('attSaveMarkAbsent')),
          ),
        ],
      ),
    );
    return go == true;
  }

  Future<void> _save() async {
    if (_saving) return;

    final attendance = context.read<AttendanceController>();
    final auth = context.read<AuthController>();
    final choir = context.read<ChoirController>().selectedChoir;
    final choirId = _existing?.choirId ?? choir?.id;
    final trError = context.tr('error');
    final trFailedSession = context.tr('attFailedCreateAttendanceSession');
    final trFailedRecords = context.tr('attFailedSaveRecords');
    final trFailedPrefix = context.tr('attFailedSaveAttendancePrefix');
    final trSuccessTitle = context.tr('attSuccessTitle');
    final trSuccess =
        '${context.tr('attRecordedSuccessMsg')} ${_people.length} ${context.tr('attRecordsSavedSuffix')}';

    void fail(String message) => Get.snackbar(
      trError,
      message,
      backgroundColor: AppColors.error,
      colorText: Colors.white,
    );

    if (_titleController.text.trim().isEmpty) {
      fail(context.tr('attEnterSessionTitleError'));
      return;
    }
    if (choirId == null || auth.currentUser == null) {
      fail(context.tr('attNoChoirSelectedError'));
      return;
    }
    if (_people.isEmpty) return;
    if (!await _confirmUnmarked()) return;

    setState(() => _saving = true);
    try {
      var sessionId = _existing?.id ?? _createdSessionId;
      if (sessionId == null) {
        final ok = await attendance.createAttendanceSession(
          choirId: choirId,
          title: _titleController.text.trim(),
          leaderId: auth.currentUser!.id,
          eventType: _eventType,
          description: _descriptionController.text.trim(),
          graceMinutes: _graceMinutes,
        );
        final created = attendance.lastCreatedSession;
        if (!ok || created == null) {
          fail(trFailedSession);
          return;
        }
        sessionId = created.id;
        _createdSessionId = sessionId;
      }

      final now = DateTime.now();
      final records = [
        for (final p in _people)
          AttendanceModel(
            id: '', // assigned by the service
            sessionId: sessionId,
            memberId: p.id,
            userId: p.userId,
            choirId: choirId,
            eventDate: now,
            status: _marks.saved(p.id),
            recordedBy: auth.currentUser!.id,
            recordedAt: now,
            notes: _notes[p.id],
            absenceReason: _marks.reason(p.id),
          ),
      ];

      if (!await attendance.recordAttendanceBatch(records)) {
        fail(trFailedRecords);
        return;
      }

      Get.back();
      Get.snackbar(
        trSuccessTitle,
        trSuccess,
        backgroundColor: AppColors.success,
        colorText: Colors.white,
      );
    } catch (e) {
      fail('$trFailedPrefix: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isNewSession
              ? context.tr('takeAttendance')
              : context.tr('attEditAttendanceTitle'),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loadingMembers
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _loadMembers,
                          child: Text(context.tr('attRetry')),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        children: [
                          _buildSessionCard(),
                          const SizedBox(height: 12),
                          _buildCounts(),
                          const SizedBox(height: 12),
                          _buildControls(visible),
                          const SizedBox(height: 8),
                          if (visible.isEmpty)
                            EmptyState(
                              icon: Icons.people_outline,
                              text: _onlyUnmarked && _marks.unmarked == 0
                                  ? context.tr('attAllMembersMarked')
                                  : context.tr('attNoMembersFoundFiltered'),
                            ),
                          for (final p in visible) _buildRow(p),
                        ],
                      ),
                    ),
                    _buildBottomBar(),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildSessionCard() {
    // An existing session keeps its title and type: only the marks change.
    final editable = _isNewSession;
    final date = _existing?.date ?? DateTime.now();
    return SoftCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: editable
                ? () => setState(() => _detailsOpen = !_detailsOpen)
                : null,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.check_circle_outline,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _titleController.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppColors.gray800,
                        ),
                      ),
                      Text(
                        '${context.tr('attType_${_eventType.name}')}  ·  ${DateFormat('EEE d MMM').format(date)}',
                        style: const TextStyle(
                          color: AppColors.gray500,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (editable)
                  Icon(
                    _detailsOpen ? Icons.expand_less : Icons.edit_outlined,
                    color: AppColors.gray500,
                  ),
              ],
            ),
          ),
          if (editable && _detailsOpen) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _titleController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('attSessionTitleLabel'),
                prefixIcon: const Icon(Icons.title),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('attDescriptionOptionalLabel'),
                prefixIcon: const Icon(Icons.description_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final t in EventType.values)
                  ChoiceChip(
                    label: Text(context.tr('attType_${t.name}')),
                    selected: _eventType == t,
                    onSelected: (_) => setState(() => _eventType = t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _graceMinutes.toString(),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.tr('attGraceMinutesLabel'),
                prefixIcon: const Icon(Icons.timer_outlined),
              ),
              onChanged: (v) {
                final minutes = int.tryParse(v);
                if (minutes != null && minutes >= 0) _graceMinutes = minutes;
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCounts() {
    Widget chip(String label, int n, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              '$n',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ],
        ),
      ),
    );

    return Row(
      children: [
        chip(
          context.tr('attPresent'),
          _marks.count(AttendanceStatus.present),
          AppColors.success,
        ),
        const SizedBox(width: 8),
        chip(
          context.tr('attLate'),
          _marks.count(AttendanceStatus.late),
          AppColors.warning,
        ),
        const SizedBox(width: 8),
        chip(
          context.tr('attAbsent'),
          _marks.count(AttendanceStatus.absent),
          AppColors.error,
        ),
        const SizedBox(width: 8),
        chip(
          context.tr('attExcused'),
          _marks.count(AttendanceStatus.excused),
          AppColors.info,
        ),
        const SizedBox(width: 8),
        chip(context.tr('attNotMarked'), _marks.unmarked, AppColors.gray500),
      ],
    );
  }

  Widget _buildControls(List<_Person> visible) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: context.tr('attSearchMembersHint'),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_searchController.clear),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(context.tr('attFilterAll')),
              selected: !_onlyUnmarked,
              onSelected: (_) => setState(() => _onlyUnmarked = false),
            ),
            ChoiceChip(
              label: Text('${context.tr('attNotMarked')} (${_marks.unmarked})'),
              selected: _onlyUnmarked,
              onSelected: (_) => setState(() => _onlyUnmarked = true),
            ),
            TextButton.icon(
              onPressed: visible.isEmpty
                  ? null
                  : () => setState(
                      () => _marks.setAll(
                        visible.map((p) => p.id),
                        AttendanceStatus.present,
                      ),
                    ),
              icon: const Icon(
                Icons.done_all,
                size: 18,
                color: AppColors.success,
              ),
              label: Text(context.tr('attAllPresent')),
            ),
            TextButton(
              onPressed: _marks.marked == 0
                  ? null
                  : () => setState(() => _marks.setAll(_marks.ids, null)),
              child: Text(context.tr('attClearMarks')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRow(_Person p) {
    final status = _marks[p.id];
    final color = _statusColor(status);

    Widget choice(AttendanceStatus value, IconData icon) {
      final selected = status == value;
      final c = _statusColor(value);
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _marks.set(p.id, selected ? null : value)),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: selected ? c : c.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: selected ? Colors.white : c),
        ),
      );
    }

    return SoftCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      accent: status == null ? null : color,
      child: Row(
        children: [
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () => setState(() => _marks.togglePresent(p.id)),
            child: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.15),
              child: Text(
                p.name.isNotEmpty ? p.name[0].toUpperCase() : '?',
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name.isEmpty ? context.tr('attUnknownMember') : p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                if (status == AttendanceStatus.excused)
                  Text(
                    '${context.tr('attExcused')}: ${absenceReasonLabel(_marks.reason(p.id), context.tr)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.info, fontSize: 12),
                  )
                else if (p.registration.isNotEmpty || p.email.isNotEmpty)
                  Text(
                    p.registration.isNotEmpty
                        ? '${context.tr('attIdPrefix')} ${p.registration}'
                        : p.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.gray500,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          choice(AttendanceStatus.present, Icons.check),
          const SizedBox(width: 6),
          choice(AttendanceStatus.late, Icons.schedule),
          const SizedBox(width: 6),
          _absenceButton(p),
        ],
      ),
    );
  }

  /// The button for someone who was not there: it asks why. It shows an
  /// excused mark too.
  Widget _absenceButton(_Person p) {
    final status = _marks[p.id];
    final excused = status == AttendanceStatus.excused;
    final selected = excused || status == AttendanceStatus.absent;
    final color = excused ? AppColors.info : AppColors.error;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _askWhyAbsent(p, selected),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          excused ? Icons.event_busy : Icons.close,
          size: 20,
          color: selected ? Colors.white : color,
        ),
      ),
    );
  }

  Future<void> _askWhyAbsent(_Person p, bool marked) async {
    final choice = await showAbsenceReasonDialog(
      context,
      name: p.name,
      canClear: marked,
    );
    if (choice == null || !mounted) return;
    setState(() => _marks.set(p.id, choice.status, reason: choice.reason));
  }

  Widget _buildBottomBar() {
    final total = _marks.total;
    final done = _marks.marked;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$done / $total ${context.tr('attMarkedSuffix')}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.gray800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 6,
                      backgroundColor: AppColors.gray200,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            FilledButton.icon(
              onPressed: _saving || _people.isEmpty ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check),
              label: Text(context.tr('save')),
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(AttendanceStatus? status) {
    switch (status) {
      case AttendanceStatus.present:
        return AppColors.success;
      case AttendanceStatus.late:
        return AppColors.warning;
      case AttendanceStatus.absent:
        return AppColors.error;
      case AttendanceStatus.excused:
        return AppColors.info;
      case null:
        return AppColors.gray500;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }
}
