import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../utils/event_directory.dart';
import '../../services/event_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../utils/event_ui.dart';
import '../../widgets/ui_kit.dart';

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
  late final _address = TextEditingController(
    text: widget.event?.address ?? '',
  );
  late final _organizer = TextEditingController(
    text: widget.event?.organizer ?? '',
  );
  late final _contact = TextEditingController(
    text: widget.event?.contact ?? '',
  );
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
    for (final c in [
      _title,
      _description,
      _venue,
      _address,
      _organizer,
      _contact,
      _capacity,
      _links,
      _weeks,
    ]) {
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
    final problem = eventDateProblem(
      starts: _starts,
      ends: _ends,
      deadline: _deadline,
      registration: _registration,
    );
    if (problem != null) {
      Helpers.showErrorSnackbar(context.tr(problem));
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
      address: _address.text,
      organizer: _organizer.text,
      contact: _contact.text,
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
    final color = colorFromHex(selectedCategory?.color ?? '#6366F1');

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
                HeroHeader(
                  icon: Icons.event_rounded,
                  title: _title.text.trim().isEmpty
                      ? (_editing
                            ? context.tr('evEditEvent')
                            : context.tr('evNewEvent'))
                      : _title.text.trim(),
                  subtitle: DateFormat(
                    'EEEE d MMMM yyyy, HH:mm',
                  ).format(_starts),
                  colors: [color, color.withValues(alpha: 0.7)],
                  stats: [
                    HeroStat(
                      selectedCategory?.name ?? '—',
                      context.tr('evCategory'),
                    ),
                    HeroStat(
                      _registration
                          ? (int.tryParse(_capacity.text.trim())?.toString() ??
                                context.tr('evUnlimitedShort'))
                          : '—',
                      context.tr('evCapacity'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('evSecBasics'),
                  icon: Icons.edit_outlined,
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
                    Text(
                      context.tr('evCategory'),
                      style: const TextStyle(color: AppColors.gray500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in categories)
                          ChoiceChip(
                            avatar: CircleAvatar(
                              radius: 6,
                              backgroundColor: colorFromHex(c.color),
                            ),
                            label: Text(c.name),
                            selected: _categoryId == c.id,
                            selectedColor: colorFromHex(
                              c.color,
                            ).withValues(alpha: 0.2),
                            onSelected: (_) => setState(() {
                              _categoryId = c.id;
                              // Rehearsals and Masses start without registration.
                              if (!_editing) {
                                _registration = c.registrationDefault;
                              }
                            }),
                          ),
                      ],
                    ),
                    if (categories.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          context.tr('evNoCategoryAllowed'),
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ),
                  ],
                ),
                FormSection(
                  title: context.tr('evSecWhen'),
                  icon: Icons.schedule_outlined,
                  children: [
                    PickerField(
                      label: context.tr('evStarts'),
                      value: _fmt(_starts),
                      onTap: () async {
                        final picked = await _pick(_starts);
                        if (picked != null) setState(() => _starts = picked);
                      },
                    ),
                    const SizedBox(height: 14),
                    PickerField(
                      label: context.tr('evEnds'),
                      value: _ends == null ? '—' : _fmt(_ends!),
                      onClear: _ends == null
                          ? null
                          : () => setState(() => _ends = null),
                      onTap: () async {
                        final picked = await _pick(
                          _ends ?? _starts.add(const Duration(hours: 2)),
                        );
                        if (picked != null) setState(() => _ends = picked);
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _venue,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.tr('evVenue'),
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _address,
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('evAddress'),
                        helperText: context.tr('evAddressHelp'),
                        prefixIcon: const Icon(Icons.map_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _organizer,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.tr('evOrganizer'),
                        helperText: context.tr('evOrganizerHelp'),
                        prefixIcon: const Icon(Icons.badge_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _contact,
                      decoration: InputDecoration(
                        labelText: context.tr('evContact'),
                        prefixIcon: const Icon(Icons.contact_phone_outlined),
                      ),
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
                            prefixIcon: const Icon(Icons.repeat),
                          ),
                        ),
                    ],
                  ],
                ),
                FormSection(
                  title: context.tr('evSecDetails'),
                  icon: Icons.notes_outlined,
                  children: [
                    TextFormField(
                      controller: _description,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('evDescription'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _links,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: context.tr('evLinks'),
                        alignLabelWithHint: true,
                        prefixIcon: const Icon(Icons.attach_file),
                      ),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('evRegistration'),
                  icon: Icons.how_to_reg_outlined,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('evRegistrationRequired')),
                      value: _registration,
                      onChanged: (v) => setState(() => _registration = v),
                    ),
                    if (_registration) ...[
                      const SizedBox(height: 6),
                      PickerField(
                        label: context.tr('evDeadline'),
                        value: _deadline == null
                            ? context.tr('evNoDeadline')
                            : _fmt(_deadline!),
                        onClear: _deadline == null
                            ? null
                            : () => setState(() => _deadline = null),
                        onTap: () async {
                          final picked = await _pick(
                            _deadline ??
                                _starts.subtract(const Duration(days: 3)),
                          );
                          if (picked != null)
                            setState(() => _deadline = picked);
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _capacity,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: context.tr('evCapacity'),
                          helperText: context.tr('evUnlimited'),
                          prefixIcon: const Icon(Icons.people_outline),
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
                  ],
                ),
                FormSection(
                  title: context.tr('evSecPublishing'),
                  icon: Icons.publish_outlined,
                  children: [
                    ChipChoice<EventStatus>(
                      label: context.tr('evStatusLabel'),
                      selected: _status,
                      colorOf: (s) => s == EventStatus.draft
                          ? AppColors.gray500
                          : AppColors.success,
                      options: [
                        (EventStatus.published, context.tr('evPublished')),
                        (EventStatus.draft, context.tr('evDraft')),
                      ],
                      onSelected: (v) => setState(() => _status = v),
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
