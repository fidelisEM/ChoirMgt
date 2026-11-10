import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import '../controllers/auth_controller.dart';
import '../controllers/join_request_controller.dart';
import '../models/models.dart';
import '../screens/choirs/find_choir_screen.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';

/// Dashboard card: the person's own join requests (waiting, approved, declined)
/// and a way to find a choir. Shows nothing for people who need neither.
class JoinStatusCard extends StatefulWidget {
  const JoinStatusCard({super.key, required this.hasChoir});

  /// Whether the person already belongs to at least one choir.
  final bool hasChoir;

  @override
  State<JoinStatusCard> createState() => _JoinStatusCardState();
}

class _JoinStatusCardState extends State<JoinStatusCard> {
  final _controller = JoinRequestController();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final userId = context.read<AuthController>().currentUser?.id;
    if (userId != null) await _controller.loadMyRequests(userId);
  }

  Future<void> _openFind() async {
    await Get.to(() => FindChoirScreen(controller: _controller));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final notices = _controller.myNotices;
        // People already in a choir only see this when something needs them.
        if (widget.hasChoir && notices.isEmpty) return const SizedBox.shrink();

        final userId = context.read<AuthController>().currentUser?.id ?? '';
        return Card(
          margin: const EdgeInsets.only(top: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('joinYourRequests'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('joinRefresh'),
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (notices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(context.tr('joinNoRequestsYet')),
                  ),
                for (final request in notices)
                  _NoticeRow(
                    request: request,
                    onCancel: () => _controller.cancel(request.id, userId),
                    onDismiss: () => _controller.dismiss(request.id),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _openFind,
                  icon: const Icon(Icons.search),
                  label: Text(context.tr('joinFindChoir')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.request,
    required this.onCancel,
    required this.onDismiss,
  });

  final JoinRequestModel request;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, String key) = switch (request.status) {
      JoinRequestStatus.approved => (
        Icons.check_circle,
        AppColors.success,
        'joinWelcomeTo',
      ),
      JoinRequestStatus.rejected => (
        Icons.cancel,
        AppColors.error,
        'joinDeclinedBy',
      ),
      _ => (Icons.hourglass_top, AppColors.warning, 'joinWaitingFor'),
    };

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(
        request.choirName.isEmpty ? '—' : request.choirName,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(context.tr(key)),
      trailing: request.isPending
          ? TextButton(
              onPressed: onCancel,
              child: Text(context.tr('joinCancelRequest')),
            )
          : TextButton(
              onPressed: onDismiss,
              child: Text(context.tr('joinDismiss')),
            ),
    );
  }
}
