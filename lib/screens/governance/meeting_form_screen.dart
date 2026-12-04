import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// Create or edit a meeting with its agenda and minutes. Minutes stay a draft
/// until they are marked approved.
class MeetingFormScreen extends StatefulWidget {
  const MeetingFormScreen({
    super.key,
    required this.choirId,
    this.meeting,
    this.committees = const [],
  });

  final String choirId;
  final BoardMeeting? meeting;

  /// The choir's committees, for a committee meeting.
  final List<GovCommittee> committees;

  @override
  State<MeetingFormScreen> createState() => _MeetingFormScreenState();
}

class _MeetingFormScreenState extends State<MeetingFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.meeting?.title ?? '');
  late final _venue = TextEditingController(text: widget.meeting?.venue ?? '');
  late final _agenda = TextEditingController(
    text: widget.meeting?.agenda ?? '',
  );
  late final _minutes = TextEditingController(
    text: widget.meeting?.minutes ?? '',
  );
  late String _kind = widget.meeting?.type ?? 'board';
  late String? _committeeId = widget.meeting?.committeeId;
  late DateTime _heldAt =
      widget.meeting?.heldAt ??
      DateTime.now().add(const Duration(days: 7)).copyWith(hour: 17, minute: 0);
  late bool _approved = widget.meeting?.approved ?? false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _venue, _agenda, _minutes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _heldAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_heldAt),
    );
    if (time == null) return;
    setState(
      () => _heldAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = context.read<AuthController>().currentUser;
    if (user == null) return;
    setState(() => _saving = true);
    final ok = await GovernanceService().saveMeeting(
      BoardMeeting(
        id: widget.meeting?.id ?? '',
        choirId: widget.choirId,
        title: _title.text,
        kind: switch (_kind) {
          'board' || 'executive' => 'board',
          'committee' => 'committee',
          _ => 'general',
        },
        meetingType: _kind,
        committeeId: _kind == 'committee' ? _committeeId : null,
        state: widget.meeting?.state,
        cancelledReason: widget.meeting?.cancelledReason,
        heldAt: _heldAt,
        venue: _venue.text,
        agenda: _agenda.text,
        minutes: _minutes.text,
        approved: _approved,
      ),
      createdBy: user.id,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('evSaved'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  Color get _kindColor {
    switch (_kind) {
      case 'committee':
        return AppColors.warning;
      case 'general':
        return AppColors.success;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _kindColor;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.meeting == null
              ? context.tr('gvNewMeeting')
              : context.tr('gvEditMeeting'),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                HeroHeader(
                  icon: Icons.groups_2_rounded,
                  title: _title.text.trim().isEmpty
                      ? context.tr('gvNewMeeting')
                      : _title.text.trim(),
                  subtitle: DateFormat(
                    'EEEE d MMMM yyyy, HH:mm',
                  ).format(_heldAt),
                  colors: [color, color.withValues(alpha: 0.7)],
                  stats: [
                    HeroStat(
                      context.tr('gvMeetingType_$_kind'),
                      context.tr('reqKind'),
                    ),
                    HeroStat(
                      _approved
                          ? context.tr('gvApproved')
                          : context.tr('evDraft'),
                      context.tr('gvMinutes'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('gvSecMeeting'),
                  icon: Icons.event_note_outlined,
                  children: [
                    TextFormField(
                      controller: _title,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('evTitle'),
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? context.tr('evTitleRequired')
                          : null,
                    ),
                    const SizedBox(height: 14),
                    ChipChoice<String>(
                      label: context.tr('reqKind'),
                      selected: _kind,
                      options: [
                        for (final k in const [
                          'board',
                          'executive',
                          'committee',
                          'agm',
                          'emergency',
                          'special',
                        ])
                          (k, context.tr('gvMeetingType_$k')),
                      ],
                      onSelected: (v) => setState(() => _kind = v),
                    ),
                    if (_kind == 'committee') ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        initialValue:
                            widget.committees.any((c) => c.id == _committeeId)
                            ? _committeeId
                            : null,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.tr('gvCommittee'),
                        ),
                        items: [
                          for (final c in widget.committees)
                            DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text(c.name),
                            ),
                        ],
                        validator: (v) =>
                            v == null ? context.tr('gvPickCommittee') : null,
                        onChanged: (v) => setState(() => _committeeId = v),
                      ),
                    ],
                    const SizedBox(height: 14),
                    PickerField(
                      label: context.tr('gvHeldOn'),
                      value: DateFormat(
                        'EEE d MMM yyyy, HH:mm',
                      ).format(_heldAt),
                      onTap: _pick,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _venue,
                      decoration: InputDecoration(
                        labelText: context.tr('evVenue'),
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('gvSecAgenda'),
                  icon: Icons.list_alt_outlined,
                  children: [
                    TextFormField(
                      controller: _agenda,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('gvAgenda'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _minutes,
                      maxLines: 10,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('gvMinutes'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('gvMinutesApproved')),
                      value: _approved,
                      onChanged: (v) => setState(() => _approved = v),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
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
                    label: Text(context.tr('evSave')),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
