import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../services/member_request_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import 'member_requests_screen.dart';

/// A prayer intention, a welfare need or feedback, sent to the choir leaders
/// who handle it. Prayer and welfare can be marked urgent; feedback can be
/// sent without the member's name.
class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({super.key, required this.type});

  final MemberRequestType type;

  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  final _message = TextEditingController();
  late String _subtype = requestSubtypes[widget.type]!.first;
  bool _urgent = false;
  bool _anonymous = false;
  bool _sending = false;

  bool get _canBeUrgent => widget.type != MemberRequestType.feedback;
  bool get _canBeAnonymous => widget.type == MemberRequestType.feedback;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  String get _hint {
    switch (widget.type) {
      case MemberRequestType.prayer:
        return context.tr('reqPrayerHint');
      case MemberRequestType.welfare:
        return context.tr('reqWelfareHint');
      default:
        return context.tr('reqFeedbackHint');
    }
  }

  Future<void> _send() async {
    if (_message.text.trim().isEmpty || _sending) return;
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    // selectedChoir is only ever set by leader-only screens, so a plain
    // member who opens this straight from the dashboard has none; fall
    // back to their own membership, or the request is saved with no choir
    // and no leader can ever see it to act on it.
    final choirs = context.read<ChoirController>();
    final choirId =
        choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
    setState(() => _sending = true);
    final ok = await MemberRequestService().create(
      choirId: choirId,
      userId: userId,
      type: widget.type,
      subject: requestSubtypeLabel(context, _subtype),
      message: _message.text,
      subtype: _subtype,
      urgent: _urgent,
      anonymous: _anonymous,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('reqSent'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('reqNotSent'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(memberRequestTypeLabel(context, widget.type))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(context.tr('reqConfidential'))),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _subtype,
                decoration: InputDecoration(labelText: context.tr('reqKind')),
                items: [
                  for (final s in requestSubtypes[widget.type]!)
                    DropdownMenuItem(
                      value: s,
                      child: Text(requestSubtypeLabel(context, s)),
                    ),
                ],
                onChanged: (v) => setState(() => _subtype = v ?? _subtype),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _message,
                maxLines: 6,
                maxLength: 1000,
                decoration: InputDecoration(hintText: _hint),
              ),
              if (_canBeUrgent)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('reqMarkUrgent')),
                  value: _urgent,
                  onChanged: (v) => setState(() => _urgent = v),
                ),
              if (_canBeAnonymous) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('reqAnonymous')),
                  subtitle: Text(context.tr('reqAnonymousNote')),
                  value: _anonymous,
                  onChanged: (v) => setState(() => _anonymous = v),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _sending ? null : _send,
                child: _sending
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.tr('reqSend')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
