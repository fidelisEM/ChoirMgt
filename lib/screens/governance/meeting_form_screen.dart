import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';

/// Create or edit a meeting with its agenda and minutes. Minutes stay a draft
/// until they are marked approved.
class MeetingFormScreen extends StatefulWidget {
  const MeetingFormScreen({super.key, required this.choirId, this.meeting});

  final String choirId;
  final BoardMeeting? meeting;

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
  late String _kind = widget.meeting?.kind ?? 'board';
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
        kind: _kind,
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

  @override
  Widget build(BuildContext context) {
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
                TextFormField(
                  controller: _title,
                  decoration: InputDecoration(labelText: context.tr('evTitle')),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? context.tr('evTitleRequired')
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  decoration: InputDecoration(labelText: context.tr('reqKind')),
                  items: [
                    for (final k in const ['board', 'committee', 'general'])
                      DropdownMenuItem(
                        value: k,
                        child: Text(context.tr('gvKind_$k')),
                      ),
                  ],
                  onChanged: (v) => setState(() => _kind = v ?? _kind),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pick,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: context.tr('gvHeldOn'),
                      suffixIcon: const Icon(Icons.event),
                    ),
                    child: Text(
                      DateFormat('EEE d MMM yyyy, HH:mm').format(_heldAt),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _venue,
                  decoration: InputDecoration(labelText: context.tr('evVenue')),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _agenda,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: context.tr('gvAgenda'),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _minutes,
                  maxLines: 10,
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
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.tr('evSave')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
