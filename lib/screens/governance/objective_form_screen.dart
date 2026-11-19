import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

Color objectiveColor(String status) {
  switch (status) {
    case 'achieved':
      return AppColors.success;
    case 'dropped':
      return AppColors.gray500;
    case 'in_progress':
      return AppColors.primary;
    default:
      return AppColors.warning;
  }
}

/// Create or edit an annual objective with its owner and progress.
class ObjectiveFormScreen extends StatefulWidget {
  const ObjectiveFormScreen({
    super.key,
    required this.choirId,
    required this.people,
    this.objective,
  });

  final String choirId;
  final Map<String, String> people;
  final BoardObjective? objective;

  @override
  State<ObjectiveFormScreen> createState() => _ObjectiveFormScreenState();
}

class _ObjectiveFormScreenState extends State<ObjectiveFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.objective?.title ?? '',
  );
  late final _description = TextEditingController(
    text: widget.objective?.description ?? '',
  );
  late int _year = widget.objective?.year ?? DateTime.now().year;
  late String _status = widget.objective?.status ?? 'planned';
  late int _progress = widget.objective?.progress ?? 0;
  late String? _owner = widget.objective?.ownerId;
  bool _saving = false;

  bool get _editing => widget.objective != null;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await GovernanceService().saveObjective(
      BoardObjective(
        id: widget.objective?.id ?? '',
        choirId: widget.choirId,
        year: _year,
        title: _title.text,
        description: _description.text,
        progress: _progress,
        status: _status,
        ownerId: _owner,
      ),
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

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('pjDelete')),
        content: Text(_title.text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('pjDelete')),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final ok = await GovernanceService().deleteObjective(widget.objective!.id);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = objectiveColor(_status);
    final now = DateTime.now().year;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? context.tr('gvEditObjective')
              : context.tr('gvNewObjective'),
        ),
        actions: [
          if (_editing)
            IconButton(
              tooltip: context.tr('pjDelete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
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
                  icon: Icons.track_changes_rounded,
                  title: _title.text.trim().isEmpty
                      ? context.tr('gvNewObjective')
                      : _title.text.trim(),
                  subtitle: context.tr('gvObjectiveSubtitle'),
                  colors: [color, color.withValues(alpha: 0.7)],
                  stats: [
                    HeroStat('$_year', context.tr('gvYear')),
                    HeroStat('$_progress%', context.tr('pjProgress')),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('gvSecObjective'),
                  icon: Icons.flag_outlined,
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
                    ChipChoice<int>(
                      label: context.tr('gvYear'),
                      selected: _year,
                      options: [
                        for (final y in [now - 1, now, now + 1]) (y, '$y'),
                      ],
                      onSelected: (v) => setState(() => _year = v),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('gvSecProgress'),
                  icon: Icons.trending_up,
                  children: [
                    ChipChoice<String>(
                      label: context.tr('pjStatus'),
                      selected: _status,
                      colorOf: objectiveColor,
                      options: [
                        for (final s in const [
                          'planned',
                          'in_progress',
                          'achieved',
                          'dropped',
                        ])
                          (s, context.tr('gvObj_$s')),
                      ],
                      onSelected: (v) => setState(() => _status = v),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '${context.tr('pjProgress')}: $_progress%',
                      style: const TextStyle(color: AppColors.gray500),
                    ),
                    Slider(
                      value: _progress.toDouble(),
                      max: 100,
                      divisions: 20,
                      label: '$_progress%',
                      onChanged: (v) => setState(() => _progress = v.round()),
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: widget.people.containsKey(_owner)
                          ? _owner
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
                        for (final e in widget.people.entries)
                          DropdownMenuItem<String?>(
                            value: e.key,
                            child: Text(
                              e.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _owner = v),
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
