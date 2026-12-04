import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/choir_settings_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_settings.dart';
import '../../widgets/page_column.dart';

bool _canEdit(BuildContext context, ChoirModel choir) {
  final me = context.read<AuthController>().currentUser?.id;
  return me != null && (me == choir.adminId || me == choir.leaderId);
}

void _say(BuildContext context, String key) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(context.tr(key))));

/// Loads the choir's settings, lets the admin or leader change them and saves
/// them for real. [build] draws the controls from the current values.
class _SettingsPage extends StatefulWidget {
  const _SettingsPage({
    required this.choir,
    required this.titleKey,
    required this.build,
    this.service,
  });

  final ChoirModel choir;
  final String titleKey;
  final ChoirSettingsService? service;
  final List<Widget> Function(
    BuildContext context,
    ChoirSettings value,
    bool canEdit,
    void Function(ChoirSettings) change,
  )
  build;

  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<_SettingsPage> {
  late final ChoirSettingsService _service =
      widget.service ?? ChoirSettingsService();
  ChoirSettings? _saved;
  ChoirSettings? _value;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final s = await _service.load(widget.choir.id);
    if (!mounted) return;
    setState(() {
      _saved = s;
      _value = s;
      _failed = s == null;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await _service.save(widget.choir.id, _value!);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _saved = _value;
    });
    _say(context, ok ? 'csSaved' : 'evSaveFailed');
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = _canEdit(context, widget.choir);
    final dirty = _value != null && _value != _saved;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(widget.titleKey)),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: _failed
            ? ListTile(
                leading: const Icon(
                  Icons.error_outline,
                  color: AppColors.error,
                ),
                title: Text(context.tr('csLoadFailed')),
                trailing: TextButton(
                  onPressed: _load,
                  child: Text(context.tr('retry')),
                ),
              )
            : _value == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (!canEdit)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        context.tr('csOnlyLeaders'),
                        style: const TextStyle(color: AppColors.gray500),
                      ),
                    ),
                  ...widget.build(
                    context,
                    _value!,
                    canEdit,
                    (v) => setState(() => _value = v),
                  ),
                  const SizedBox(height: 16),
                  if (canEdit)
                    FilledButton(
                      onPressed: dirty && !_saving ? _save : null,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(context.tr('save')),
                    ),
                ],
              ),
      ),
    );
  }
}

/// When members are reminded about events and contributions.
class ReminderSettingsScreen extends StatelessWidget {
  const ReminderSettingsScreen({super.key, required this.choir, this.service});
  final ChoirModel choir;
  final ChoirSettingsService? service;

  @override
  Widget build(BuildContext context) => _SettingsPage(
    choir: choir,
    service: service,
    titleKey: 'settingsReminderSchedule',
    build: (context, v, canEdit, change) => [
      Card(
        child: Column(
          children: [
            SwitchListTile(
              title: Text(context.tr('settingsEventReminders')),
              subtitle: Text(context.tr('csEventsOnDesc')),
              value: v.remindEvents,
              onChanged: canEdit
                  ? (x) => change(v.copyWith(remindEvents: x))
                  : null,
            ),
            ListTile(
              title: Text(context.tr('csEventsWhen')),
              trailing: DropdownButton<int>(
                key: const Key('eventHours'),
                value:
                    ChoirSettings.eventHourChoices.contains(
                      v.eventReminderHours,
                    )
                    ? v.eventReminderHours
                    : 24,
                onChanged: canEdit && v.remindEvents
                    ? (x) => change(v.copyWith(eventReminderHours: x))
                    : null,
                items: [
                  for (final h in ChoirSettings.eventHourChoices)
                    DropdownMenuItem(
                      value: h,
                      child: Text('$h ${context.tr('csHoursBefore')}'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Column(
          children: [
            SwitchListTile(
              title: Text(context.tr('settingsPaymentReminders')),
              subtitle: Text(context.tr('csContribOnDesc')),
              value: v.remindContributions,
              onChanged: canEdit
                  ? (x) => change(v.copyWith(remindContributions: x))
                  : null,
            ),
            ListTile(
              title: Text(context.tr('csContribWhen')),
              trailing: DropdownButton<int>(
                key: const Key('contribDays'),
                value:
                    ChoirSettings.contributionDayChoices.contains(
                      v.contributionReminderDays,
                    )
                    ? v.contributionReminderDays
                    : 3,
                onChanged: canEdit && v.remindContributions
                    ? (x) => change(v.copyWith(contributionReminderDays: x))
                    : null,
                items: [
                  for (final d in ChoirSettings.contributionDayChoices)
                    DropdownMenuItem(
                      value: d,
                      child: Text(
                        d == 0
                            ? context.tr('csOnDueDate')
                            : '$d ${context.tr('csDaysBefore')}',
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          context.tr('csReminderNote'),
          style: const TextStyle(fontSize: 12, color: AppColors.gray500),
        ),
      ),
    ],
  );
}

/// The grace period new attendance sessions start with.
class AttendanceSettingsScreen extends StatelessWidget {
  const AttendanceSettingsScreen({
    super.key,
    required this.choir,
    this.service,
  });
  final ChoirModel choir;
  final ChoirSettingsService? service;

  @override
  Widget build(BuildContext context) => _SettingsPage(
    choir: choir,
    service: service,
    titleKey: 'settingsAttendanceSettings',
    build: (context, v, canEdit, change) => [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('settingsGracePeriod'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(context.tr('csGraceBody')),
              Slider(
                key: const Key('grace'),
                min: ChoirSettings.graceRange.min.toDouble(),
                max: ChoirSettings.graceRange.max.toDouble(),
                divisions:
                    (ChoirSettings.graceRange.max -
                        ChoirSettings.graceRange.min) ~/
                    5,
                label: '${v.graceMinutes}',
                value: v.graceMinutes.toDouble(),
                onChanged: canEdit
                    ? (x) => change(v.copyWith(graceMinutes: x.round()))
                    : null,
              ),
              Text('${v.graceMinutes} ${context.tr('attMinutesSuffix')}'),
            ],
          ),
        ),
      ),
    ],
  );
}

/// The choir's own wording for its usual messages.
class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key, required this.choir, this.service});
  final ChoirModel choir;
  final ChoirSettingsService? service;

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  late final ChoirSettingsService _service =
      widget.service ?? ChoirSettingsService();
  List<MessageTemplate>? _templates;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final custom = await _service.customTemplates(widget.choir.id);
    if (!mounted) return;
    setState(() {
      _failed = custom == null;
      _templates = custom == null ? null : mergedTemplates(custom);
    });
  }

  Future<void> _edit(MessageTemplate t) async {
    final result = await showDialog<_TemplateEdit>(
      context: context,
      builder: (_) => _TemplateDialog(template: t, canReset: t.custom),
    );
    if (result == null || !mounted) return;
    final ok = result.reset
        ? await _service.resetTemplate(widget.choir.id, t.key)
        : await _service.saveTemplate(
            widget.choir.id,
            t.key,
            result.subject,
            result.body,
          );
    if (!mounted) return;
    _say(context, ok ? 'csSaved' : 'evSaveFailed');
    if (ok) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = _canEdit(context, widget.choir);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('settingsMessageTemplates')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: _failed
            ? ListTile(
                leading: const Icon(
                  Icons.error_outline,
                  color: AppColors.error,
                ),
                title: Text(context.tr('csLoadFailed')),
                trailing: TextButton(
                  onPressed: _load,
                  child: Text(context.tr('retry')),
                ),
              )
            : _templates == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(context.tr('csTemplatesHint')),
                  const SizedBox(height: 8),
                  for (final t in _templates!)
                    Card(
                      child: ListTile(
                        title: Text(context.tr(templateNameKey(t.key))),
                        subtitle: Text(
                          t.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Chip(
                          label: Text(
                            context.tr(t.custom ? 'csCustom' : 'csBuiltIn'),
                          ),
                        ),
                        onTap: canEdit ? () => _edit(t) : null,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _TemplateEdit {
  const _TemplateEdit({this.subject = '', this.body = '', this.reset = false});
  final String subject;
  final String body;
  final bool reset;
}

// Owns its controllers so they are disposed with the dialog.
class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({required this.template, required this.canReset});
  final MessageTemplate template;
  final bool canReset;

  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  late final _subject = TextEditingController(text: widget.template.subject);
  late final _body = TextEditingController(text: widget.template.body);

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  bool get _valid =>
      _subject.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr(templateNameKey(widget.template.key))),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('templateSubject'),
              controller: _subject,
              maxLength: 150,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('csTemplateSubject'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('templateBody'),
              controller: _body,
              maxLines: 6,
              maxLength: 2000,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('csTemplateBody'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.canReset)
        TextButton(
          onPressed: () =>
              Navigator.pop(context, const _TemplateEdit(reset: true)),
          child: Text(context.tr('csUseBuiltIn')),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: _valid
            ? () => Navigator.pop(
                context,
                _TemplateEdit(
                  subject: _subject.text.trim(),
                  body: _body.text.trim(),
                ),
              )
            : null,
        child: Text(context.tr('save')),
      ),
    ],
  );
}
