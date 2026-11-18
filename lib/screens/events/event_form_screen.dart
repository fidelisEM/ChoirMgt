import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/event_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';

/// Create or edit an event: what, where, when, and whether people register.
class EventFormScreen extends StatefulWidget {
  const EventFormScreen({
    super.key,
    required this.choirId,
    required this.categories,
    this.event,
    this.initialDay,
  });

  final String choirId;
  final List<EventCategory> categories;
  final EventModel? event;
  final DateTime? initialDay;

  @override
  State<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends State<EventFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.event?.title ?? '');
  late final _description = TextEditingController(
    text: widget.event?.description ?? '',
  );
  late final _venue = TextEditingController(text: widget.event?.venue ?? '');
  late final _capacity = TextEditingController(
    text: widget.event?.capacity?.toString() ?? '',
  );
  late final _links = TextEditingController(
    text: [
      for (final l in widget.event?.links ?? const <EventLink>[])
        '${l.title} | ${l.url}',
    ].join('\n'),
  );
  late final _weeks = TextEditingController(text: '4');

  String? _categoryId;
  late DateTime _starts;
  DateTime? _ends;
  late bool _registration = widget.event?.registrationRequired ?? false;
  DateTime? _deadline;
  late EventStatus _status = widget.event?.status == EventStatus.draft
      ? EventStatus.draft
      : EventStatus.published;
  bool _repeat = false;
  bool _saving = false;

  bool get _editing => widget.event != null;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    final day = widget.initialDay ?? DateTime.now();
    _starts = e?.startsAt ?? DateTime(day.year, day.month, day.day, 17);
    _ends = e?.endsAt;
    _deadline = e?.registrationDeadline;
    _categoryId = e?.categoryId ?? _allowedCategories.firstOrNull?.id;
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _venue, _capacity, _links, _weeks]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Categories this person may create events in: everything for event
  /// managers, only rehearsals for the music director.
  List<EventCategory> get _allowedCategories {
    final perms = context.read<MyChoirPermissions>();
    final all =
        perms.can(ChoirPermission.manageEvents, widget.choirId) ||
        perms.can(ChoirPermission.manageCommitteeEvents, widget.choirId);
    return widget.categories.where((c) => all || c.isRehearsal).toList();
  }

  Future<DateTime?> _pick(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  List<EventLink> _parseLinks() => [
    for (final line in _links.text.split('\n'))
      if (line.trim().isNotEmpty)
        if (line.contains('|'))
          EventLink(
            title: line.split('|').first.trim(),
            url: line.split('|').sublist(1).join('|').trim(),
          )
        else
          EventLink(title: line.trim(), url: line.trim()),
  ];

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_ends != null && !_ends!.isAfter(_starts)) {
      Helpers.showErrorSnackbar(context.tr('evEndBeforeStart'));
      return;
    }
    final user = context.read<AuthController>().currentUser;
    if (user == null) return;

    final model = EventModel(
      id: widget.event?.id ?? '',
      choirId: widget.choirId,
      categoryId: _categoryId,
      title: _title.text,
      description: _description.text,
      venue: _venue.text,
      startsAt: _starts,
      endsAt: _ends,
      status: _status,
      registrationRequired: _registration,
      registrationDeadline: _registration ? _deadline : null,
      capacity: _registration ? int.tryParse(_capacity.text.trim()) : null,
      links: _parseLinks(),
      seriesId: widget.event?.seriesId,
    );

    setState(() => _saving = true);
    final service = EventService();
    final ok = _editing
        ? await service.update(model, createdBy: user.id)
        : await service.create(
                model,
                createdBy: user.id,
                repeatWeeks: _repeat
                    ? (int.tryParse(_weeks.text.trim()) ?? 1).clamp(1, 52)
                    : 1,
              ) >
              0;
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('evSaved'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  String _fmt(DateTime d) => DateFormat('EEE d MMM yyyy, HH:mm').format(d);

  @override
  Widget build(BuildContext context) {
    final categories = _allowedCategories;
    final selectedCategory = widget.categories
        .where((c) => c.id == _categoryId)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing ? context.tr('evEditEvent') : context.tr('evNewEvent'),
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
                DropdownButtonFormField<String?>(
                  initialValue: categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.tr('evCategory'),
                  ),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    _categoryId = v;
                    final chosen = widget.categories
                        .where((c) => c.id == v)
                        .firstOrNull;
                    // Rehearsals and Masses start without registration.
                    if (!_editing && chosen != null) {
                      _registration = chosen.registrationDefault;
                    }
                  }),
                ),
                const SizedBox(height: 12),
                _DateField(
                  label: context.tr('evStarts'),
                  value: _fmt(_starts),
                  onTap: () async {
                    final picked = await _pick(_starts);
                    if (picked != null) setState(() => _starts = picked);
                  },
                ),
                const SizedBox(height: 12),
                _DateField(
                  label: context.tr('evEnds'),
                  value: _ends == null ? '—' : _fmt(_ends!),
                  onTap: () async {
                    final picked = await _pick(
                      _ends ?? _starts.add(const Duration(hours: 2)),
                    );
                    if (picked != null) setState(() => _ends = picked);
                  },
                  onClear: _ends == null
                      ? null
                      : () => setState(() => _ends = null),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _venue,
                  decoration: InputDecoration(labelText: context.tr('evVenue')),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: context.tr('evDescription'),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _links,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: context.tr('evLinks')),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('evRegistrationRequired')),
                  value: _registration,
                  onChanged: (v) => setState(() => _registration = v),
                ),
                if (_registration) ...[
                  _DateField(
                    label: context.tr('evDeadline'),
                    value: _deadline == null
                        ? context.tr('evNoDeadline')
                        : _fmt(_deadline!),
                    onTap: () async {
                      final picked = await _pick(
                        _deadline ?? _starts.subtract(const Duration(days: 3)),
                      );
                      if (picked != null) setState(() => _deadline = picked);
                    },
                    onClear: _deadline == null
                        ? null
                        : () => setState(() => _deadline = null),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _capacity,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: context.tr('evCapacity'),
                      helperText: context.tr('evUnlimited'),
                    ),
                    validator: (v) {
                      final text = (v ?? '').trim();
                      if (text.isEmpty) return null;
                      final n = int.tryParse(text);
                      return n == null || n < 1
                          ? context.tr('evCapacity')
                          : null;
                    },
                  ),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<EventStatus>(
                  initialValue: _status,
                  decoration: InputDecoration(
                    labelText: context.tr('evStatusLabel'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: EventStatus.published,
                      child: Text(context.tr('evPublished')),
                    ),
                    DropdownMenuItem(
                      value: EventStatus.draft,
                      child: Text(context.tr('evDraft')),
                    ),
                  ],
                  onChanged: (v) =>
                      setState(() => _status = v ?? EventStatus.published),
                ),
                if (!_editing) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('evRepeat')),
                    value: _repeat,
                    onChanged: (v) => setState(() => _repeat = v),
                  ),
                  if (_repeat)
                    TextFormField(
                      controller: _weeks,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.tr('evRepeatTimes'),
                      ),
                    ),
                ],
                if (selectedCategory == null && categories.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      context.tr('evNoCategoryAllowed'),
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                const SizedBox(height: 20),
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

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: onClear == null
              ? const Icon(Icons.event)
              : IconButton(icon: const Icon(Icons.clear), onPressed: onClear),
        ),
        child: Text(value),
      ),
    );
  }
}
