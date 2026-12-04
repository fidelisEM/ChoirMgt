import 'package:flutter/material.dart';

import '../utils/app_translations.dart';
import '../utils/voice_part.dart';
import 'dashboard/dash_palette.dart';

/// Statuses a member can be given.
const memberStatuses = ['active', 'inactive', 'suspended'];

/// Asks which status to give [count] members and, for inactive or suspended,
/// why. Says plainly how many people it will change. Returns null if backed
/// out.
Future<({String status, String? reason})?> showMemberStatusDialog(
  BuildContext context, {
  required int count,
  String? name,
  String? current,
}) => showDialog<({String status, String? reason})>(
  context: context,
  builder: (_) => _StatusDialog(count: count, name: name, current: current),
);

class _StatusDialog extends StatefulWidget {
  const _StatusDialog({required this.count, this.name, this.current});

  final int count;
  final String? name;
  final String? current;

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  final _reason = TextEditingController();
  late String _status = widget.current == 'active' ? 'inactive' : 'active';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  bool get _needsReason => _status != 'active';
  bool get _ok => !_needsReason || _reason.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('mdStatusTitle')),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.name ??
                    context
                        .tr('mdWillChange')
                        .replaceAll('{n}', '${widget.count}'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Dash.navy,
                ),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: _status,
                onChanged: (v) => setState(() => _status = v ?? _status),
                child: Column(
                  children: [
                    for (final s in memberStatuses)
                      RadioListTile<String>(
                        dense: true,
                        title: Text(context.tr('mdStatus_$s')),
                        subtitle: Text(context.tr('mdStatusHelp_$s')),
                        value: s,
                      ),
                  ],
                ),
              ),
              if (_needsReason) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _reason,
                  maxLines: 2,
                  maxLength: 300,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: context.tr('mdReason'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              Text(
                context.tr('mdStatusKept'),
                style: const TextStyle(fontSize: 12, color: Dash.mute),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
        FilledButton(
          onPressed: _ok
              ? () => Navigator.pop(context, (
                  status: _status,
                  reason: _needsReason ? _reason.text.trim() : null,
                ))
              : null,
          style: FilledButton.styleFrom(backgroundColor: Dash.navy),
          child: Text(context.tr('update')),
        ),
      ],
    );
  }
}

/// Asks which voice part to give [count] members, or to clear it. Returns the
/// choice, where a null voice means clear; null if backed out.
Future<({String? voice})?> showMemberVoiceDialog(
  BuildContext context, {
  required int count,
}) => showDialog<({String? voice})>(
  context: context,
  builder: (dialog) => SimpleDialog(
    title: Text(
      '${dialog.tr('mdVoiceTitle')}\n'
      '${dialog.tr('mdWillChange').replaceAll('{n}', '$count')}',
      style: const TextStyle(fontSize: 16),
    ),
    children: [
      for (final v in voiceParts)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialog, (voice: v)),
          child: Text(voicePartLabel(dialog, v)),
        ),
      SimpleDialogOption(
        onPressed: () => Navigator.pop(dialog, (voice: null)),
        child: Text(
          dialog.tr('mdVoiceClear'),
          style: const TextStyle(color: Dash.mute),
        ),
      ),
    ],
  ),
);
