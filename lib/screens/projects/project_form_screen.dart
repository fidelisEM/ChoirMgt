import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/member_service.dart';
import '../../services/project_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';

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
        : widget.project!.budget!.round().toString(),
  );
  late final _report = TextEditingController(
    text: widget.project?.finalReport ?? '',
  );

  late String _area = widget.project?.area ?? 'other';
  late ProjectStatus _status = widget.project?.status ?? ProjectStatus.planned;
  late bool _public = widget.project?.isPublic ?? true;
  late int _manual = widget.project?.manualProgress ?? 0;
  String? _responsible;
  DateTime? _starts;
  DateTime? _ends;
  Map<String, String> _people = {};
  bool _saving = false;

  bool get _editing => widget.project != null;

  @override
  void initState() {
    super.initState();
    final p = widget.project;
    _responsible = p?.responsibleId;
    _starts = p?.startsOn;
    _ends = p?.endsOn;
    _loadPeople();
  }

  @override
  void dispose() {
    for (final c in [_title, _objective, _expected, _budget, _report]) {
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
    if (_starts != null && _ends != null && _ends!.isBefore(_starts!)) {
      Helpers.showErrorSnackbar(context.tr('evEndBeforeStart'));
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
      startsOn: _starts,
      endsOn: _ends,
      status: _status,
      manualProgress: _manual,
      isPublic: _public,
      finalReport: _report.text.trim().isEmpty ? null : _report.text.trim(),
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

  @override
  Widget build(BuildContext context) {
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
                TextFormField(
                  controller: _title,
                  decoration: InputDecoration(labelText: context.tr('pjTitle')),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? context.tr('evTitleRequired')
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _area,
                  decoration: InputDecoration(labelText: context.tr('pjArea')),
                  items: [
                    for (final a in projectAreas)
                      DropdownMenuItem(
                        value: a,
                        child: Text(context.tr('pjArea_$a')),
                      ),
                  ],
                  onChanged: (v) => setState(() => _area = v ?? _area),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _objective,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: context.tr('pjObjective'),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _expected,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: context.tr('pjExpected'),
                  ),
                ),
                const SizedBox(height: 12),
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
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _responsible = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _budget,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: context.tr('pjBudget'),
                    prefixText: 'TZS ',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final d = await _pickDate(_starts);
                          if (d != null) setState(() => _starts = d);
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: context.tr('pjStarts'),
                          ),
                          child: Text(_fmt(_starts)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final d = await _pickDate(_ends ?? _starts);
                          if (d != null) setState(() => _ends = d);
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: context.tr('pjEnds'),
                          ),
                          child: Text(_fmt(_ends)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ProjectStatus>(
                  initialValue: _status,
                  decoration: InputDecoration(
                    labelText: context.tr('pjStatus'),
                  ),
                  items: [
                    for (final s in ProjectStatus.values)
                      DropdownMenuItem(
                        value: s,
                        child: Text(context.tr('pjStatus_${s.value}')),
                      ),
                  ],
                  onChanged: (v) => setState(() => _status = v ?? _status),
                ),
                const SizedBox(height: 12),
                Text(
                  '${context.tr('pjProgress')} (${context.tr('pjProgressNote')}): $_manual%',
                  style: const TextStyle(color: AppColors.gray500),
                ),
                Slider(
                  value: _manual.toDouble(),
                  max: 100,
                  divisions: 20,
                  label: '$_manual%',
                  onChanged: (v) => setState(() => _manual = v.round()),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('pjPublic')),
                  subtitle: Text(context.tr('pjPublicNote')),
                  value: _public,
                  onChanged: (v) => setState(() => _public = v),
                ),
                if (_status == ProjectStatus.completed ||
                    _report.text.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _report,
                    maxLines: 5,
                    decoration: InputDecoration(
                      labelText: context.tr('pjReport'),
                      hintText: context.tr('pjReportHint'),
                    ),
                  ),
                ],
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
