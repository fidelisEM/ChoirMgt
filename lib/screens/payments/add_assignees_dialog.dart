import 'package:flutter/material.dart';

import '../../models/contribution_model.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/contribution_ui.dart';

/// Adds more members (or choirs) to a contribution that already exists:
/// anyone in its unit who is not on it yet. Returns true when some were added.
Future<bool> showAddAssigneesDialog(
  BuildContext context, {
  required Contribution contribution,
  required Set<String> alreadyOn,
}) async {
  final done = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _AddAssignees(contribution: contribution, alreadyOn: alreadyOn),
  );
  return done == true;
}

class _Pick {
  _Pick(this.id, this.title, this.subtitle, double? amount)
    : controller = TextEditingController(
        text: amount == null ? '' : amount.round().toString(),
      );
  final String id;
  final String title;
  final String subtitle;
  final TextEditingController controller;
  bool included = false;
}

class _AddAssignees extends StatefulWidget {
  const _AddAssignees({required this.contribution, required this.alreadyOn});
  final Contribution contribution;
  final Set<String> alreadyOn;

  @override
  State<_AddAssignees> createState() => _AddAssigneesState();
}

class _AddAssigneesState extends State<_AddAssignees> {
  final _service = ContributionService();
  List<_Pick> _picks = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _choirs => widget.contribution.target == ContributionTarget.choirs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final p in _picks) {
      p.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final c = widget.contribution;
    final fallback = c.defaultAmount;
    final List<_Pick> picks;
    if (_choirs) {
      final choirs = await _service.scopeChoirs(c.choirId, c.scopeLevel);
      picks = [
        for (final x in choirs)
          if (!widget.alreadyOn.contains(x.id))
            _Pick(x.id, x.name, x.parish, fallback),
      ];
    } else {
      final members = await _service.scopeMembers(c.choirId, c.scopeLevel);
      picks = [
        for (final m in members)
          if (!widget.alreadyOn.contains(m.id))
            _Pick(m.id, m.name, m.choirName, fallback),
      ];
    }
    if (!mounted) return;
    setState(() {
      _picks = picks;
      _loading = false;
    });
  }

  Future<void> _save() async {
    final amounts = <String, double>{};
    for (final p in _picks.where((p) => p.included)) {
      final v = double.tryParse(p.controller.text.trim());
      if (v == null || v <= 0) {
        return setState(() => _error = context.tr('ctEnterAmounts'));
      }
      amounts[p.id] = v;
    }
    if (amounts.isEmpty) {
      return setState(
        () => _error = context.tr(_choirs ? 'ctSelectOneChoir' : 'ctSelectOne'),
      );
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await _service.addAssignees(widget.contribution, amounts);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr(_choirs ? 'ctAddChoirs' : 'ctAddMembers')),
      content: SizedBox(
        width: 460,
        height: 420,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : _picks.isEmpty
            ? Center(child: Text(context.tr('ctNobodyToAdd')))
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      children: [
                        for (final p in _picks)
                          Row(
                            children: [
                              Checkbox(
                                value: p.included,
                                onChanged: (v) =>
                                    setState(() => p.included = v ?? false),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.title,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (p.subtitle.isNotEmpty)
                                      Text(
                                        p.subtitle,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Sky.mute,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 100,
                                child: TextField(
                                  controller: p.controller,
                                  enabled: p.included,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(context.tr('cancel')),
        ),
        if (!_loading && _picks.isNotEmpty)
          ElevatedButton(
            onPressed: _saving ? null : _save,
            child: Text(context.tr('add')),
          ),
      ],
    );
  }
}
