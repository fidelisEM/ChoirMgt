import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';

/// Asks why: reversing, correcting or moving a payment needs a reason, which
/// is recorded in the audit trail. Returns the reason, or null if cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabelKey = 'confirm',
}) async {
  final controller = TextEditingController();
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[Text(message), const SizedBox(height: 12)],
            TextField(
              controller: controller,
              autofocus: true,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('reasonLabel'),
                errorText: error,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) {
                setLocal(() => error = context.tr('reasonRequired'));
              } else {
                Navigator.pop(dialog, text);
              }
            },
            child: Text(context.tr(confirmLabelKey)),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
}
