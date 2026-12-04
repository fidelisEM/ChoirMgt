import 'package:flutter/material.dart';

import '../services/repertoire_service.dart';
import '../utils/app_translations.dart';
import '../utils/music_history.dart';

/// Asks why something is being archived. Null when cancelled; otherwise a
/// reason that is not blank.
Future<String?> askMusicReason(BuildContext context, {required String title}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(title: title),
  );
}

// Owns its controller so it is disposed with the dialog, not while the close
// animation is still running.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title});
  final String title;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _c,
      autofocus: true,
      maxLines: 2,
      maxLength: 300,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: context.tr('muReason'),
        helperText: context.tr('muArchiveHint'),
        border: const OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: _c.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _c.text.trim()),
        child: Text(context.tr('olArchive')),
      ),
    ],
  );
}

/// Shows what has happened to a song or programme.
Future<void> showMusicHistory(
  BuildContext context, {
  required String refId,
  RepertoireService? service,
}) {
  final svc = service ?? RepertoireService();
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(dialogContext.tr('muHistory')),
      content: SizedBox(
        width: 420,
        child: FutureBuilder<List<MusicHistoryEntry>>(
          future: svc.history(refId),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final rows = snap.data ?? const [];
            if (rows.isEmpty) return Text(context.tr('muNoHistory'));
            return ListView(
              shrinkWrap: true,
              children: [
                for (final e in rows)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr(musicActionKey(e.action))),
                    subtitle: Text(
                      [
                        '${e.createdAt.year}-${e.createdAt.month.toString().padLeft(2, '0')}-${e.createdAt.day.toString().padLeft(2, '0')}',
                        if (e.actorName != null) e.actorName!,
                        if (e.reason != null) e.reason!,
                      ].join(' · '),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(dialogContext.tr('close')),
        ),
      ],
    ),
  );
}
