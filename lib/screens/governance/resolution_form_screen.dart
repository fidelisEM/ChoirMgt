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
import '../../widgets/ui_kit.dart';

Color resolutionColor(ResolutionStatus status) {
  switch (status) {
    case ResolutionStatus.proposed:
    case ResolutionStatus.underReview:
      return AppColors.gray500;
    case ResolutionStatus.approved:
      return AppColors.success;
    case ResolutionStatus.rejected:
      return AppColors.error;
    case ResolutionStatus.deferred:
      return AppColors.warning;
    case ResolutionStatus.inProgress:
    case ResolutionStatus.completed:
    case ResolutionStatus.implemented:
      return AppColors.primary;
  }
}

/// Create or edit a board resolution: what was decided, by whom, by when and
/// how it is being carried out.
class ResolutionFormScreen extends StatefulWidget {
  const ResolutionFormScreen({
    super.key,
    required this.choirId,
    required this.people,
    required this.meetings,
    this.resolution,
  });

  final String choirId;
  final Map<String, String> people;
  final List<BoardMeeting> meetings;
  final BoardResolution? resolution;

  @override
  State<ResolutionFormScreen> createState() => _ResolutionFormScreenState();
}

class _ResolutionFormScreenState extends State<ResolutionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.resolution?.title ?? '',
  );
  late final _description = TextEditingController(
    text: widget.resolution?.description ?? '',
  );
  late final _notes = TextEditingController(
    text: widget.resolution?.implementationNotes ?? '',
  );
  late ResolutionStatus _status =
      widget.resolution?.status ?? ResolutionStatus.proposed;
  late String? _responsible = widget.resolution?.responsibleId;
  late String? _meetingId = widget.resolution?.meetingId;
  late DateTime? _deadline = widget.resolution?.deadline;
  bool _saving = false;

  bool get _editing => widget.resolution != null;

  @override
  void dispose() {
    for (final c in [_title, _description, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = context.read<AuthController>().currentUser?.id ?? '';
    setState(() => _saving = true);
    final ok = await GovernanceService().saveResolution(
      BoardResolution(
        id: widget.resolution?.id ?? '',
        choirId: widget.choirId,
        meetingId: _meetingId,
        title: _title.text,
        description: _description.text,
        status: _status,
        responsibleId: _responsible,
        deadline: _deadline,
        implementationNotes: _notes.text,
        decidedAt: widget.resolution?.decidedAt,
      ),
      createdBy: me,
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
    final ok = await GovernanceService().deleteResolution(
      widget.resolution!.id,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = resolutionColor(_status);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? context.tr('gvEditResolution')
              : context.tr('gvNewResolution'),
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
                  icon: Icons.how_to_vote_rounded,
                  title: _title.text.trim().isEmpty
                      ? context.tr('gvNewResolution')
                      : _title.text.trim(),
                  subtitle: context.tr('gvResolutionSubtitle'),
                  colors: [color, color.withValues(alpha: 0.7)],
                  stats: [
                    HeroStat(
                      context.tr('gvRes_${_status.value}'),
                      context.tr('pjStatus'),
                    ),
                    HeroStat(
                      _deadline == null
                          ? '—'
                          : DateFormat('d MMM').format(_deadline!),
                      context.tr('gvDeadline'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('gvSecResolution'),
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
                    DropdownButtonFormField<String?>(
                      initialValue:
                          widget.meetings.any((m) => m.id == _meetingId)
                          ? _meetingId
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.tr('gvFromMeeting'),
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(context.tr('pjNobody')),
                        ),
                        for (final m in widget.meetings)
                          DropdownMenuItem<String?>(
                            value: m.id,
                            child: Text(
                              m.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _meetingId = v),
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('gvSecDecision'),
                  icon: Icons.gavel_outlined,
                  children: [
                    ChipChoice<ResolutionStatus>(
                      label: context.tr('pjStatus'),
                      selected: _status,
                      colorOf: resolutionColor,
                      options: [
                        for (final s in ResolutionStatus.values)
                          if (s != ResolutionStatus.implemented ||
                              _status == ResolutionStatus.implemented)
                            (s, context.tr('gvRes_${s.value}')),
                      ],
                      onSelected: (v) => setState(() => _status = v),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String?>(
                      initialValue: widget.people.containsKey(_responsible)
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
                        for (final e in widget.people.entries)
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
                    PickerField(
                      label: context.tr('gvDeadline'),
                      value: _deadline == null
                          ? '—'
                          : DateFormat('EEE d MMM yyyy').format(_deadline!),
                      onClear: _deadline == null
                          ? null
                          : () => setState(() => _deadline = null),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _deadline ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) setState(() => _deadline = d);
                      },
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('gvSecFollowUp'),
                  icon: Icons.fact_check_outlined,
                  children: [
                    TextFormField(
                      controller: _notes,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('gvImplementation'),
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
