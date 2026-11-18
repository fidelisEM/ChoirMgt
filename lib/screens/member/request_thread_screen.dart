import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/member_request_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/request_updates.dart';
import '../../widgets/page_column.dart';
import 'member_requests_screen.dart';

String requestStatusLabel(BuildContext context, MemberRequestStatus status) {
  switch (status) {
    case MemberRequestStatus.pending:
      return context.tr('reqStatusPending');
    case MemberRequestStatus.inReview:
      return context.tr('reqStatusInReview');
    case MemberRequestStatus.responded:
      return context.tr('reqStatusResponded');
    case MemberRequestStatus.resolved:
      return context.tr('reqStatusResolved');
    case MemberRequestStatus.rejected:
      return context.tr('reqStatusRejected');
  }
}

Color requestStatusColor(MemberRequestStatus status) {
  switch (status) {
    case MemberRequestStatus.pending:
      return AppColors.warning;
    case MemberRequestStatus.inReview:
      return AppColors.primary;
    case MemberRequestStatus.responded:
      return AppColors.primary;
    case MemberRequestStatus.resolved:
      return AppColors.success;
    case MemberRequestStatus.rejected:
      return AppColors.error;
  }
}

/// One request and its conversation. The member follows up here; an officer
/// answers here ([asStaff]).
class RequestThreadScreen extends StatefulWidget {
  const RequestThreadScreen({
    super.key,
    required this.request,
    this.asStaff = false,
  });

  final MemberRequestModel request;
  final bool asStaff;

  @override
  State<RequestThreadScreen> createState() => _RequestThreadScreenState();
}

class _RequestThreadScreenState extends State<RequestThreadScreen> {
  final _service = MemberRequestService();
  final _input = TextEditingController();
  late MemberRequestModel _request = widget.request;
  List<MemberRequestMessage> _messages = [];
  List<MemberRequestNote> _notes = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final messages = await _service.messages(_request.id);
    final notes = widget.asStaff
        ? await _service.notes(_request.id)
        : <MemberRequestNote>[];
    // Pick up the status the trigger may have changed.
    final fresh = widget.asStaff
        ? null
        : (await _service.mine(
            _request.userId,
          )).where((r) => r.id == _request.id).firstOrNull;
    if (!mounted) return;
    setState(() {
      _messages = messages;
      _notes = notes;
      if (fresh != null) _request = fresh;
      _loading = false;
    });
    if (!widget.asStaff) await RequestUpdates.markSeen(_request);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final me = context.read<AuthController>().currentUser?.id ?? '';
    setState(() => _sending = true);
    final ok = await _service.addMessage(
      requestId: _request.id,
      senderId: me,
      fromStaff: widget.asStaff,
      body: text,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _input.clear();
      await _load();
    } else {
      Helpers.showErrorSnackbar(context.tr('reqNotSent'));
    }
  }

  Future<void> _take() async {
    final me = context.read<AuthController>().currentUser?.id ?? '';
    final ok = await _service.take(_request.id, me);
    if (!mounted) return;
    if (ok) Helpers.showSuccessSnackbar(context.tr('reqTaken'));
    await _load();
  }

  Future<void> _addNote() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('reqAddNote')),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: InputDecoration(hintText: context.tr('reqNoteHint')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('evSave')),
          ),
        ],
      ),
    );
    final text = controller.text;
    controller.dispose();
    if (ok != true || text.trim().isEmpty || !mounted) return;
    final me = context.read<AuthController>().currentUser?.id ?? '';
    await _service.addNote(requestId: _request.id, authorId: me, body: text);
    if (mounted) await _load();
  }

  /// What only the leaders see: who took the case and their private notes.
  Widget _staffPanel(BuildContext context) {
    final me = context.read<AuthController>().currentUser?.id ?? '';
    final mine = _request.assignedTo == me;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lock_outline, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('reqPrivateNotes'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (_request.isOpen && !mine)
                TextButton(
                  onPressed: _take,
                  child: Text(context.tr('reqTake')),
                ),
              TextButton(
                onPressed: _addNote,
                child: Text(context.tr('reqAddNote')),
              ),
            ],
          ),
          if (_request.assignedTo != null)
            Text(
              mine
                  ? context.tr('reqTaken')
                  : context.tr('reqAssignedElsewhere'),
              style: const TextStyle(color: AppColors.gray500, fontSize: 12),
            ),
          for (final note in _notes)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${DateFormat.yMMMd().add_Hm().format(note.createdAt.toLocal())}  ·  ${note.body}',
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _close(MemberRequestStatus status) async {
    final me = context.read<AuthController>().currentUser?.id ?? '';
    final ok = await _service.respond(
      requestId: _request.id,
      status: status,
      reviewerId: me,
      response: _request.response,
    );
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('reqAnswered'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('reqAnswerFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = requestStatusColor(_request.status);
    // A member can follow up until it is closed; an officer can answer
    // until it is closed too.
    final canWrite = _request.isOpen;

    return Scaffold(
      appBar: AppBar(
        title: Text(memberRequestTypeLabel(context, _request.type)),
        actions: [
          if (widget.asStaff && _request.isOpen) ...[
            TextButton(
              onPressed: () => _close(MemberRequestStatus.rejected),
              child: Text(
                context.tr('reqReject'),
                style: const TextStyle(color: AppColors.error),
              ),
            ),
            TextButton(
              onPressed: () => _close(MemberRequestStatus.resolved),
              child: Text(context.tr('reqResolve')),
            ),
          ],
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: Column(
            children: [
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  requestStatusLabel(context, _request.status),
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (_request.handledAt != null)
                                Text(
                                  '${context.tr('reqUpdated')} ${DateFormat.yMMMd().add_Hm().format(_request.handledAt!.toLocal())}',
                                  style: const TextStyle(
                                    color: AppColors.gray500,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _Bubble(
                            who: widget.asStaff
                                ? requestSenderLabel(context, _request)
                                : context.tr('reqYou'),
                            body: [
                              if (_request.subject.isNotEmpty) _request.subject,
                              _request.message,
                            ].join('\n\n'),
                            at: _request.createdAt,
                            mine: !widget.asStaff,
                          ),
                          for (final m in _messages)
                            _Bubble(
                              who: m.fromStaff
                                  ? context.tr('reqLeaders')
                                  : (widget.asStaff
                                        ? requestSenderLabel(context, _request)
                                        : context.tr('reqYou')),
                              body: m.body,
                              at: m.createdAt,
                              mine: m.fromStaff == widget.asStaff,
                            ),
                          if (widget.asStaff) _staffPanel(context),
                          if (!canWrite)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Center(
                                child: Text(
                                  context.tr('reqClosed'),
                                  style: const TextStyle(
                                    color: AppColors.gray500,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              if (canWrite)
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    color: Colors.white,
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText: widget.asStaff
                                  ? context.tr('reqWriteAnswer')
                                  : context.tr('reqWriteFollowUp'),
                              border: InputBorder.none,
                              filled: false,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.send_rounded),
                          color: AppColors.primary,
                          onPressed: _sending ? null : _send,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.who,
    required this.body,
    required this.at,
    required this.mine,
  });

  final String who;
  final String body;
  final DateTime at;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$who  ·  ${DateFormat.yMMMd().add_Hm().format(at.toLocal())}',
              style: const TextStyle(color: AppColors.gray500, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(body),
          ],
        ),
      ),
    );
  }
}
