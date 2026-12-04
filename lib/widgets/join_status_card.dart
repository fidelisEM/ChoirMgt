import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import '../controllers/auth_controller.dart';
import '../controllers/join_request_controller.dart';
import '../models/models.dart';
import '../screens/choirs/find_choir_screen.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'custom_widgets.dart';
import '../screens/choirs/request_choir_screen.dart';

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
        return GlassCard(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.how_to_reg,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tr('joinYourRequests'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.gray800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('joinRefresh'),
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh, color: AppColors.gray500),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (notices.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.gray100,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    context.tr('joinNoRequestsYet'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.gray600),
                  ),
                ),
              for (final request in notices)
                _NoticeRow(
                  request: request,
                  onCancel: () => _controller.cancel(request.id, userId),
                  onDismiss: () => _controller.dismiss(request.id),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _openFind,
                  icon: const Icon(Icons.search),
                  label: Text(context.tr('joinFindChoir')),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              if (!widget.hasChoir)
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const RequestChoirScreen(),
                      ),
                    ),
                    child: Text(context.tr('crNotListed')),
                  ),
                ),
            ],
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

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.15),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.choirName.isEmpty ? '—' : request.choirName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr(key),
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                // Why it was declined, when the reviewer said.
                if (request.status == JoinRequestStatus.rejected &&
                    (request.response ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      request.response!.trim(),
                      style: const TextStyle(
                        color: AppColors.gray600,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: request.isPending ? onCancel : onDismiss,
            child: Text(
              context.tr(
                request.isPending ? 'joinCancelRequest' : 'joinDismiss',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
