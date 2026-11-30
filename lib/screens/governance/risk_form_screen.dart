import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/governance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

Color riskColor(String level) {
  switch (level) {
    case 'high':
      return AppColors.error;
    case 'medium':
      return AppColors.warning;
    default:
      return AppColors.success;
  }
}

/// Create or edit an entry in the risk register: what could go wrong, how
/// serious it is and how it is being handled.
class RiskFormScreen extends StatefulWidget {
  const RiskFormScreen({
    super.key,
    required this.choirId,
    required this.people,
    this.risk,
  });

  final String choirId;
  final Map<String, String> people;
  final BoardRisk? risk;

  @override
  State<RiskFormScreen> createState() => _RiskFormScreenState();
}

class _RiskFormScreenState extends State<RiskFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.risk?.title ?? '');
  late final _description = TextEditingController(
    text: widget.risk?.description ?? '',
  );
  late final _mitigation = TextEditingController(
    text: widget.risk?.mitigation ?? '',
  );
  late int _likelihood = widget.risk?.likelihood ?? 2;
  late int _impact = widget.risk?.impact ?? 2;
  late String _status = widget.risk?.status ?? 'open';
  late String? _owner = widget.risk?.ownerId;
  bool _saving = false;

  bool get _editing => widget.risk != null;

  BoardRisk get _current => BoardRisk(
    id: widget.risk?.id ?? '',
    choirId: widget.choirId,
    title: _title.text,
    description: _description.text,
    likelihood: _likelihood,
    impact: _impact,
    status: _status,
    ownerId: _owner,
    mitigation: _mitigation.text,
  );

  @override
  void dispose() {
    for (final c in [_title, _description, _mitigation]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await GovernanceService().saveRisk(_current);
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
    final ok = await GovernanceService().deleteRisk(widget.risk!.id);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final risk = _current;
    final color = riskColor(risk.level);
    final levels = [
      for (final n in [1, 2, 3]) (n, context.tr('gvLevel_$n')),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing ? context.tr('gvEditRisk') : context.tr('gvNewRisk'),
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
                  icon: Icons.warning_amber_rounded,
                  title: _title.text.trim().isEmpty
                      ? context.tr('gvNewRisk')
                      : _title.text.trim(),
                  subtitle: context.tr('gvRiskSubtitle'),
                  colors: [color, color.withValues(alpha: 0.7)],
                  stats: [
                    HeroStat(
                      context.tr('gvLevelName_${risk.level}'),
                      context.tr('gvScore'),
                    ),
                    HeroStat('${risk.score}/9', context.tr('gvScore')),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('gvSecRisk'),
                  icon: Icons.report_problem_outlined,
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
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('evDescription'),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('gvSecRating'),
                  icon: Icons.speed_outlined,
                  children: [
                    ChipChoice<int>(
                      label: context.tr('gvLikelihood'),
                      selected: _likelihood,
                      options: levels,
                      onSelected: (v) => setState(() => _likelihood = v),
                    ),
                    const SizedBox(height: 14),
                    ChipChoice<int>(
                      label: context.tr('gvImpact'),
                      selected: _impact,
                      options: levels,
                      onSelected: (v) => setState(() => _impact = v),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('gvSecHandling'),
                  icon: Icons.shield_outlined,
                  children: [
                    ChipChoice<String>(
                      label: context.tr('pjStatus'),
                      selected: _status,
                      options: [
                        for (final s in const ['open', 'mitigating', 'closed'])
                          (s, context.tr('gvRisk_$s')),
                      ],
                      onSelected: (v) => setState(() => _status = v),
                    ),
                    const SizedBox(height: 14),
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
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _mitigation,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('gvMitigation'),
                        alignLabelWithHint: true,
                      ),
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
