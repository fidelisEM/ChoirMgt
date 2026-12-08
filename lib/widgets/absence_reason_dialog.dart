import 'package:flutter/material.dart';

import '../models/models.dart';
import '../utils/absence_reason.dart';
import '../utils/app_translations.dart';

/// What was chosen for someone who was not there. A null [status] means the
/// mark is to be removed.
class AbsenceChoice {
  const AbsenceChoice(this.status, [this.reason]);

  final AttendanceStatus? status;
  final String? reason;
}

/// Asks why someone is absent. No reason is a plain absence; any reason makes
/// it excused. Returns null when closed without choosing.
Future<AbsenceChoice?> showAbsenceReasonDialog(
  BuildContext context, {
  String name = '',
  bool canClear = false,
}) => showDialog<AbsenceChoice>(
  context: context,
  builder: (_) => AbsenceReasonDialog(name: name, canClear: canClear),
);

class AbsenceReasonDialog extends StatefulWidget {
  const AbsenceReasonDialog({super.key, this.name = '', this.canClear = false});

  final String name;
  final bool canClear;

  @override
  State<AbsenceReasonDialog> createState() => _AbsenceReasonDialogState();
}

class _AbsenceReasonDialogState extends State<AbsenceReasonDialog> {
  final _otherController = TextEditingController();
  bool _typing = false;

  @override
  void dispose() {
    _otherController.dispose();
    super.dispose();
  }

  void _choose(AttendanceStatus? status, [String? reason]) =>
      Navigator.of(context).pop(AbsenceChoice(status, reason));

  void _chooseOther() {
    final words = _otherController.text.trim();
    _choose(
      AttendanceStatus.excused,
      words.isEmpty ? otherAbsenceReason : words,
    );
  }

  Widget _option(IconData icon, String label, VoidCallback onTap) => ListTile(
    dense: true,
    leading: Icon(icon, size: 20),
    title: Text(label),
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.name.isEmpty
            ? context.tr('attReasonTitle')
            : '${widget.name}: ${context.tr('attReasonTitle')}',
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _typing
                ? [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: TextField(
                        controller: _otherController,
                        autofocus: true,
                        maxLength: 100,
                        decoration: InputDecoration(
                          labelText: context.tr('attReasonOtherHint'),
                        ),
                        onSubmitted: (_) => _chooseOther(),
                      ),
                    ),
                    FilledButton(
                      onPressed: _chooseOther,
                      child: Text(context.tr('attOk')),
                    ),
                  ]
                : [
                    _option(
                      Icons.close,
                      context.tr('attReasonNone'),
                      () => _choose(AttendanceStatus.absent),
                    ),
                    const Divider(height: 1),
                    for (final code in absenceReasons)
                      _option(
                        Icons.event_busy,
                        context.tr(absenceReasonKey(code)),
                        code == otherAbsenceReason
                            ? () => setState(() => _typing = true)
                            : () => _choose(AttendanceStatus.excused, code),
                      ),
                    if (widget.canClear) ...[
                      const Divider(height: 1),
                      _option(
                        Icons.undo,
                        context.tr('attReasonClearMark'),
                        () => _choose(null),
                      ),
                    ],
                  ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('cancel')),
        ),
      ],
    );
  }
}
