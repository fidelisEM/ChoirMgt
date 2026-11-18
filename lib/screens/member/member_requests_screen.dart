import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/member_request_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import 'request_thread_screen.dart';

String memberRequestTypeLabel(BuildContext context, MemberRequestType type) {
  switch (type) {
    case MemberRequestType.profileCorrection:
      return context.tr('reqTypeProfile');
    case MemberRequestType.paymentCorrection:
      return context.tr('reqTypePayment');
    case MemberRequestType.attendanceCorrection:
      return context.tr('reqTypeAttendance');
    case MemberRequestType.prayer:
      return context.tr('reqTypePrayer');
    case MemberRequestType.welfare:
      return context.tr('reqTypeWelfare');
    case MemberRequestType.feedback:
      return context.tr('reqTypeFeedback');
  }
}

String requestSubtypeLabel(BuildContext context, String? subtype) =>
    subtype == null ? '' : context.tr('reqSub_$subtype');

/// Who sent it, as leaders see it: no name when the member asked to stay
/// anonymous.
String requestSenderLabel(BuildContext context, MemberRequestModel request) {
  if (request.anonymous) return context.tr('reqAnonymousMember');
  return request.userName.isEmpty ? request.userEmail : request.userName;
}

enum RequestFilter { all, urgent, mine, prayer, welfare, feedback, corrections }

bool matchesRequestFilter(
  MemberRequestModel request,
  RequestFilter filter,
  String me,
) {
  switch (filter) {
    case RequestFilter.all:
      return true;
    case RequestFilter.urgent:
      return request.urgent;
    case RequestFilter.mine:
      return request.assignedTo == me;
    case RequestFilter.prayer:
      return request.type == MemberRequestType.prayer;
    case RequestFilter.welfare:
      return request.type == MemberRequestType.welfare;
    case RequestFilter.feedback:
      return request.type == MemberRequestType.feedback;
    case RequestFilter.corrections:
      return request.type == MemberRequestType.profileCorrection ||
          request.type == MemberRequestType.paymentCorrection ||
          request.type == MemberRequestType.attendanceCorrection;
  }
}

/// What members asked their leaders to look at. The database only returns the
/// kinds of request this person may handle.
class MemberRequestsScreen extends StatefulWidget {
  const MemberRequestsScreen({super.key, required this.choirs});

  final List<ChoirModel> choirs;

  @override
  State<MemberRequestsScreen> createState() => _MemberRequestsScreenState();
}

class _MemberRequestsScreenState extends State<MemberRequestsScreen> {
  final _service = MemberRequestService();
  List<MemberRequestModel> _requests = [];
  bool _loading = true;
  RequestFilter _filter = RequestFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await _service.forStaff(
      widget.choirs.map((c) => c.id).toList(),
    );
    if (!mounted) return;
    setState(() {
      _requests = rows;
      _loading = false;
    });
  }

  Future<void> _open(MemberRequestModel request) async {
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => RequestThreadScreen(request: request, asStaff: true),
      ),
    );
    await _load();
  }

  String _choirName(String id) => widget.choirs
      .firstWhere((c) => c.id == id, orElse: () => widget.choirs.first)
      .name;

  Future<void> _answer(
    MemberRequestModel request,
    MemberRequestStatus status,
  ) async {
    final reviewer = context.read<AuthController>().currentUser?.id ?? '';
    final note = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          status == MemberRequestStatus.resolved
              ? context.tr('reqResolve')
              : context.tr('reqReject'),
        ),
        content: TextField(
          controller: note,
          maxLines: 3,
          decoration: InputDecoration(hintText: context.tr('reqAnswerHint')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('reqSend')),
          ),
        ],
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (confirmed != true) return;

    // The answer goes into the conversation so the member reads it there.
    if (text.isNotEmpty) {
      await _service.addMessage(
        requestId: request.id,
        senderId: reviewer,
        fromStaff: true,
        body: text,
      );
    }

    final ok = await _service.respond(
      requestId: request.id,
      status: status,
      reviewerId: reviewer,
      response: text.isEmpty ? null : text,
    );
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('reqAnswered'));
      await _load();
    } else {
      Helpers.showErrorSnackbar(context.tr('reqAnswerFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthController>().currentUser?.id ?? '';
    final shown = sortForLeaders(
      _requests.where((r) => matchesRequestFilter(r, _filter, me)).toList(),
    );
    final open = shown.where((r) => r.needsAction).toList();
    final closed = shown.where((r) => !r.needsAction).toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('reqMemberRequests'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final f in RequestFilter.values)
                            ChoiceChip(
                              label: Text(context.tr('reqFilter_${f.name}')),
                              selected: _filter == f,
                              onSelected: (_) => setState(() => _filter = f),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (open.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: Text(
                              context.tr('reqNoOpen'),
                              style: const TextStyle(color: AppColors.gray500),
                            ),
                          ),
                        ),
                      for (final request in open)
                        _RequestCard(
                          request: request,
                          choirName: _choirName(request.choirId),
                          onOpen: () => _open(request),
                          onResolve: () =>
                              _answer(request, MemberRequestStatus.resolved),
                          onReject: () =>
                              _answer(request, MemberRequestStatus.rejected),
                        ),
                      if (closed.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          context.tr('joinReviewed'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.gray800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final request in closed)
                          _RequestCard(
                            request: request,
                            choirName: _choirName(request.choirId),
                            onOpen: () => _open(request),
                          ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.choirName,
    required this.onOpen,
    this.onResolve,
    this.onReject,
  });

  final MemberRequestModel request;
  final String choirName;
  final VoidCallback onOpen;
  final VoidCallback? onResolve;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final who = requestSenderLabel(context, request);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onOpen,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              memberRequestTypeLabel(context, request.type),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${context.tr('reqFrom')}: $who  ·  $choirName  ·  ${DateFormat.yMMMd().format(request.createdAt)}',
              style: const TextStyle(color: AppColors.gray500, fontSize: 13),
            ),
            if (request.subject.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                request.subject,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 8),
            Text(request.message),
            if ((request.response ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                request.response!,
                style: const TextStyle(
                  fontStyle: FontStyle.italic,
                  color: AppColors.gray500,
                ),
              ),
            ],
            if (onResolve != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                      ),
                      child: Text(context.tr('reqReject')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: onResolve,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success,
                      ),
                      child: Text(context.tr('reqResolve')),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
