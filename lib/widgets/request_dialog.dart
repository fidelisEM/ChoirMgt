import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../models/models.dart';
import '../services/member_request_service.dart';
import '../utils/app_translations.dart';
import '../utils/helpers.dart';

/// Asks the member what is wrong and sends it to the choir's leaders.
/// Returns true when the request was sent.
Future<bool> showRequestDialog(
  BuildContext context, {
  required String title,
  required String hint,
  required MemberRequestType type,
  required String? choirId,
  String? refId,
  String? subject,
}) async {
  final userId = context.read<AuthController>().currentUser?.id ?? '';
  final controller = TextEditingController();
  final sent = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      var sending = false;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            maxLines: 4,
            maxLength: 500,
            autofocus: true,
            decoration: InputDecoration(hintText: hint),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(dialogContext),
              child: Text(context.tr('cancel')),
            ),
            FilledButton(
              onPressed: sending
                  ? null
                  : () async {
                      if (controller.text.trim().isEmpty) return;
                      setState(() => sending = true);
                      final ok = await MemberRequestService().create(
                        choirId: choirId,
                        userId: userId,
                        type: type,
                        subject: subject ?? title,
                        message: controller.text,
                        refId: refId,
                      );
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, ok);
                      }
                    },
              child: Text(context.tr('reqSend')),
            ),
          ],
        ),
      );
    },
  );
  controller.dispose();
  if (sent == true) {
    Helpers.showSuccessSnackbar(context.tr('reqSent'));
  } else if (sent == false) {
    Helpers.showErrorSnackbar(context.tr('reqNotSent'));
  }
  return sent == true;
}
