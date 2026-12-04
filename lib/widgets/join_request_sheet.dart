import 'package:flutter/material.dart';

import '../models/choir_model.dart';
import '../models/user_model.dart';
import '../utils/app_translations.dart';
import '../utils/choir_search.dart';
import 'dashboard/dash_palette.dart';

/// Asks the person to confirm a request to join [choir]: it shows what will be
/// sent (their name and contact details, which the choir's leaders see) and
/// takes an optional short message. Returns the message (empty when none), or
/// null if they back out.
Future<String?> showJoinRequestSheet(
  BuildContext context, {
  required ChoirModel choir,
  required UserModel? user,
}) => showDialog<String>(
  context: context,
  builder: (_) => JoinRequestSheet(choir: choir, user: user),
);

class JoinRequestSheet extends StatefulWidget {
  const JoinRequestSheet({super.key, required this.choir, this.user});

  final ChoirModel choir;
  final UserModel? user;

  static const maxMessage = 300;

  @override
  State<JoinRequestSheet> createState() => _JoinRequestSheetState();
}

class _JoinRequestSheetState extends State<JoinRequestSheet> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final place = choirPlace(widget.choir);
    Widget row(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: Dash.mute),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: Dash.ink),
            ),
          ),
        ],
      ),
    );
    return AlertDialog(
      title: Text(context.tr('chJoinTitle')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.choir.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: Dash.navy,
                ),
              ),
              if (place.isNotEmpty)
                Text(
                  place,
                  style: const TextStyle(fontSize: 12, color: Dash.mute),
                ),
              const SizedBox(height: 12),
              Text(
                context.tr('chJoinIntro'),
                style: const TextStyle(fontSize: 13, color: Dash.mute),
              ),
              if (user != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Dash.paper,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('chJoinSentWith'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Dash.mute,
                        ),
                      ),
                      row(Icons.person_outline, user.fullName),
                      if (user.email.isNotEmpty)
                        row(Icons.email_outlined, user.email),
                      if (user.phoneNumber.isNotEmpty)
                        row(Icons.phone_outlined, user.phoneNumber),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _message,
                maxLines: 3,
                maxLength: JoinRequestSheet.maxMessage,
                decoration: InputDecoration(
                  labelText: context.tr('chJoinMessage'),
                  hintText: context.tr('joinMessageHint'),
                  border: const OutlineInputBorder(),
                ),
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
          onPressed: () => Navigator.pop(context, _message.text.trim()),
          style: FilledButton.styleFrom(backgroundColor: Dash.navy),
          child: Text(context.tr('chJoinSend')),
        ),
      ],
    );
  }
}
