import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../utils/project_directory.dart';
import '../../services/member_service.dart';
import '../../services/project_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';
import 'projects_screen.dart';

/// Create or edit a project: its objective, who is responsible, the budget,
/// the timeline and what it should achieve.
class ProjectFormScreen extends StatefulWidget {
  const ProjectFormScreen({super.key, required this.choirId, this.project});

  final String choirId;
  final ProjectModel? project;

  @override
  State<ProjectFormScreen> createState() => _ProjectFormScreenState();
}

class _ProjectFormScreenState extends State<ProjectFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.project?.title ?? '');
  late final _objective = TextEditingController(
    text: widget.project?.objective ?? '',
  );
  late final _expected = TextEditingController(
    text: widget.project?.expectedResults ?? '',
  );
  late final _budget = TextEditingController(
    text: (widget.project?.budget ?? 0) == 0
        ? ''
        : _plain(widget.project!.budget!),
  );
  late final _location = TextEditingController(
    text: widget.project?.location ?? '',
  );
  late final _target = TextEditingController(
    text: widget.project?.fundraisingTarget == null
        ? ''
        : _plain(widget.project!.fundraisingTarget!),
  );

  late String _area = widget.project?.area ?? 'other';

  /// The status moves through the approval steps on the project's page, never
  /// from this form: a new project is a draft.
  late final ProjectStatus _status =
      widget.project?.status ?? ProjectStatus.draft;
  late String _priority = widget.project?.priority ?? 'normal';

  /// Null until chosen: a project must say which currency its money is in.
  String? _currency;
  static const _currencies = ['TZS', 'KES', 'UGX', 'USD', 'EUR', 'GBP'];

  /// The budget and currency are fixed once a project is submitted.
  bool get _moneyLocked =>
      _editing &&
      _status != ProjectStatus.draft &&
      _status != ProjectStatus.rejected;
  late bool _public = widget.project?.isPublic ?? true;
  late int _manual = widget.project?.manualProgress ?? 0;
  String? _responsible;
  DateTime? _starts;
  DateTime? _ends;
  Map<String, String> _people = {};
  bool _saving = false;

  /// 1500 for 1500.0, and 1500.5 as it is: nothing is rounded away.
  static String _plain(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  bool get _editing => widget.project != null;

  @override
  void initState() {
    super.initState();
    final p = widget.project;
    _responsible = p?.responsibleId;
    _currency = p?.currency;
    _starts = p?.startsOn;
    _ends = p?.endsOn;
    _loadPeople();
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _objective,
      _expected,
      _budget,
      _location,
      _target,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPeople() async {
    final rows = await MemberService().getChoirMembersWithUserInfo(
      widget.choirId,
    );
    if (!mounted) return;
    setState(() {
      _people = {
        for (final m in rows)
          if (((m['user_id'] ?? '') as String).isNotEmpty)
            m['user_id'] as String:
                (((m['users'] as Map?)?['full_name'] ?? '') as String).isEmpty
                ? (((m['users'] as Map?)?['email'] ?? '') as String)
                : ((m['users'] as Map)['full_name'] as String),
      };
    });
  }

  Future<DateTime?> _pickDate(DateTime? current) => showDatePicker(
    context: context,
    initialDate: current ?? DateTime.now(),
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final problem = projectFormProblem(
      title: _title.text,
      currency: _currency ?? '',
      budgetText: _budget.text,
      targetText: _target.text,
      starts: _starts,
      ends: _ends,
    );
    if (problem != null) {
      Helpers.showErrorSnackbar(context.tr(problem));
      return;
    }
    final user = context.read<AuthController>().currentUser;
    if (user == null) return;

    final model = ProjectModel(
      id: widget.project?.id ?? '',
      choirId: widget.choirId,
      title: _title.text,
      objective: _objective.text,
      expectedResults: _expected.text,
      area: _area,
      responsibleId: _responsible,
      budget: double.tryParse(_budget.text.replaceAll(',', '').trim()) ?? 0,
      currency: _currency ?? '',
      startsOn: _starts,
      endsOn: _ends,
      status: _status,
      manualProgress: _manual,
      isPublic: _public,
      priority: _priority,
      location: _location.text,
      fundraisingTarget: double.tryParse(
        _target.text.replaceAll(',', '').trim(),
      ),
    );

    setState(() => _saving = true);
    final service = ProjectService();
    final ok = _editing
        ? await service.update(model)
        : await service.create(model, createdBy: user.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('evSaved'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  String _fmt(DateTime? d) =>
      d == null ? '—' : DateFormat('EEE d MMM yyyy').format(d);

  IconData _areaIcon(String area) {
    switch (area) {
      case 'spiritual':
        return Icons.church_outlined;
      case 'musical':
        return Icons.music_note_outlined;
      case 'welfare':
        return Icons.volunteer_activism_outlined;
      case 'financial':
        return Icons.savings_outlined;
      case 'mission':
        return Icons.public_outlined;
      case 'digital':
        return Icons.devices_outlined;
      case 'social':
        return Icons.celebration_outlined;
      default:
        return Icons.category_outlined;
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppColors.gray800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _dateField(String label, DateTime? value, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.event_outlined, size: 20),
        ),
        child: Text(_fmt(value)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = projectStatusColor(_status);
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? context.tr('pjEdit') : context.tr('pjNew')),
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
                  icon: Icons.assignment_rounded,
                  title: _title.text.trim().isEmpty
                      ? (_editing ? context.tr('pjEdit') : context.tr('pjNew'))
                      : _title.text.trim(),
                  subtitle: context.tr('pjFormSubtitle'),
                  colors: [statusColor, statusColor.withValues(alpha: 0.7)],
                  stats: [
                    HeroStat(
                      context.tr('pjStatus_${_status.value}'),
                      context.tr('pjStatus'),
                    ),
                    HeroStat(context.tr('pjArea_$_area'), context.tr('pjArea')),
                  ],
                ),
                const SizedBox(height: 16),
                _section(context.tr('pjSectionBasics'), Icons.edit_outlined, [
                  TextFormField(
                    controller: _title,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: context.tr('pjTitle'),
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? context.tr('evTitleRequired')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    context.tr('pjArea'),
                    style: const TextStyle(color: AppColors.gray500),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in projectAreas)
                        ChoiceChip(
                          avatar: Icon(_areaIcon(a), size: 18),
                          label: Text(context.tr('pjArea_$a')),
                          selected: _area == a,
                          onSelected: (_) => setState(() => _area = a),
                        ),
                    ],
                  ),
                ]),
                _section(context.tr('pjSectionGoal'), Icons.flag_outlined, [
                  TextFormField(
                    controller: _objective,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: context.tr('pjObjective'),
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _expected,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: context.tr('pjExpected'),
                      alignLabelWithHint: true,
                    ),
                  ),
                ]),
                _section(
                  context.tr('pjSectionPeople'),
                  Icons.groups_2_outlined,
                  [
                    DropdownButtonFormField<String?>(
                      initialValue: _people.containsKey(_responsible)
                          ? _responsible
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.tr('pjResponsible'),
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(context.tr('pjNobody')),
                        ),
                        for (final e in _people.entries)
                          DropdownMenuItem<String?>(
                            value: e.key,
                            child: Text(
                              e.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _responsible = v),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String?>(
                      initialValue: _currency,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.tr('pjCurrency'),
                        helperText: _moneyLocked
                            ? context.tr('pjBudgetLocked')
                            : context.tr('pjCurrencyHelp'),
                      ),
                      items: [
                        for (final c in {..._currencies, ?_currency})
                          DropdownMenuItem<String?>(value: c, child: Text(c)),
                      ],
                      onChanged: _moneyLocked
                          ? null
                          : (v) => setState(() => _currency = v),
                      validator: (v) =>
                          v == null ? context.tr('pjCurrencyRequired') : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _budget,
                      enabled: !_moneyLocked,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.tr('pjBudget'),
                        prefixText: _currency == null ? null : '$_currency ',
                        prefixIcon: const Icon(Icons.payments_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _target,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.tr('pjFundraisingTarget'),
                        helperText: context.tr('pjFundraisingHelp'),
                        prefixText: _currency == null ? null : '$_currency ',
                        prefixIcon: const Icon(
                          Icons.volunteer_activism_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
                _section(
                  context.tr('pjSectionTimeline'),
                  Icons.date_range_outlined,
                  [
                    Row(
                      children: [
                        Expanded(
                          child: _dateField(
                            context.tr('pjStarts'),
                            _starts,
                            () async {
                              final d = await _pickDate(_starts);
                              if (d != null) setState(() => _starts = d);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _dateField(
                            context.tr('pjEnds'),
                            _ends,
                            () async {
                              final d = await _pickDate(_ends ?? _starts);
                              if (d != null) setState(() => _ends = d);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _location,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.tr('pjLocation'),
                        prefixIcon: const Icon(Icons.place_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.tr('pjPriority'),
                      style: const TextStyle(color: AppColors.gray500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final pr in const [
                          'low',
                          'normal',
                          'high',
                          'urgent',
                        ])
                          ChoiceChip(
                            label: Text(context.tr('pjPriority_$pr')),
                            selected: _priority == pr,
                            onSelected: (_) => setState(() => _priority = pr),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _editing
                          ? context.tr('pjStatusFromPage')
                          : context.tr('pjNewIsDraft'),
                      style: const TextStyle(
                        color: AppColors.gray500,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${context.tr('pjProgress')} ($_manual%)',
                            style: const TextStyle(color: AppColors.gray500),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _manual.clamp(0, 99).toDouble(),
                      max: 99,
                      divisions: 33,
                      label: '$_manual%',
                      onChanged: (v) => setState(() => _manual = v.round()),
                    ),
                    Text(
                      context.tr('pjProgressNote'),
                      style: const TextStyle(
                        color: AppColors.gray400,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                _section(
                  context.tr('pjSectionVisibility'),
                  Icons.visibility_outlined,
                  [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('pjPublic')),
                      subtitle: Text(context.tr('pjPublicNote')),
                      value: _public,
                      onChanged: (v) => setState(() => _public = v),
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
