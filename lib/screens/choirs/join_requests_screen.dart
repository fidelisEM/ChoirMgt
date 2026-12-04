import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../controllers/join_request_controller.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';

/// Lets a choir's admin or leader approve or reject people who asked to join.
class JoinRequestsScreen extends StatelessWidget {
  const JoinRequestsScreen({
    super.key,
    required this.choirId,
    required this.choirName,
  });

  final String choirId;
  final String choirName;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => JoinRequestController()..loadChoirRequests(choirId),
      child: _JoinRequestsView(choirId: choirId, choirName: choirName),
    );
  }
}

class _JoinRequestsView extends StatelessWidget {
  const _JoinRequestsView({required this.choirId, required this.choirName});

  final String choirId;
  final String choirName;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JoinRequestController>();
    final pending = controller.pending;
    final reviewed = controller.requests.where((r) => !r.isPending).toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('joinRequests'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: controller.isLoading && controller.requests.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => controller.loadChoirRequests(choirId),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: _sidePadding(context),
                    vertical: 16,
                  ),
                  children: [
                    _Header(choirName: choirName, waiting: pending.length),
                    const SizedBox(height: 16),
                    if (controller.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          controller.errorMessage!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ),
                    if (pending.isEmpty)
                      const _EmptyState()
                    else
                      for (final request in pending)
                        _PendingTile(request: request),
                    if (reviewed.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        context.tr('joinReviewed'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.gray800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final request in reviewed)
                        _ReviewedTile(request: request),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

/// Keeps the cards in a readable column: 24px gutters on phones, centred at
/// 640px wide on large screens.
double _sidePadding(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width > 688 ? (width - 640) / 2 : 24;
}

String _displayName(JoinRequestModel request) =>
    request.userName.isEmpty ? request.userEmail : request.userName;

String _initial(String name) =>
    name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ],
);

class _Header extends StatelessWidget {
  const _Header({required this.choirName, required this.waiting});

  final String choirName;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary,
            AppColors.primary.withValues(alpha: 0.75),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.group_add_rounded, color: Colors.white, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              choirName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$waiting',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 56,
            color: AppColors.gray400.withValues(alpha: 0.8),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('joinNoPending'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray500),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.gray500),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.gray500, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.request});

  final JoinRequestModel request;

  /// Asks why a request is being rejected. Null if the reviewer backs out;
  /// an empty text if they give no reason.
  Future<String?> _askReason(BuildContext context) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.tr('joinRejectTitle')),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 300,
          decoration: InputDecoration(
            hintText: dialogContext.tr('joinRejectReason'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(dialogContext.tr('cancel')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(dialogContext.tr('joinRejectConfirm')),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _decide(BuildContext context, {required bool approve}) async {
    final controller = context.read<JoinRequestController>();
    final okText = context.tr(
      approve ? 'joinApprovedMessage' : 'joinRejectedMessage',
    );
    final failText = context.tr('joinActionFailed');

    String? reason;
    if (!approve) {
      reason = await _askReason(context);
      if (reason == null) return; // cancelled
    }
    final ok = approve
        ? await controller.approve(request)
        : await controller.reject(
            request,
            response: reason!.isEmpty ? null : reason,
          );

    Get.snackbar(
      ok ? okText : failText,
      ok ? request.userName : (controller.errorMessage ?? ''),
      backgroundColor: ok ? AppColors.success : AppColors.error,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<JoinRequestController>().isLoading;
    final name = _displayName(request);
    final message = (request.message ?? '').trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Text(
                  _initial(name),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                        color: AppColors.gray800,
                      ),
                    ),
                    if (request.userEmail.isNotEmpty &&
                        request.userName.isNotEmpty)
                      _InfoRow(
                        icon: Icons.email_outlined,
                        text: request.userEmail,
                      ),
                    if (request.userPhone.isNotEmpty)
                      _InfoRow(
                        icon: Icons.phone_outlined,
                        text: request.userPhone,
                      ),
                    _InfoRow(
                      icon: Icons.schedule,
                      text: DateFormat.yMMMd().format(request.createdAt),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.gray400.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                message,
                style: const TextStyle(
                  fontStyle: FontStyle.italic,
                  color: AppColors.gray800,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _decide(context, approve: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                  ),
                  icon: const Icon(Icons.close),
                  label: Text(context.tr('joinReject')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => _decide(context, approve: true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                  ),
                  icon: const Icon(Icons.check),
                  label: Text(context.tr('joinApprove')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReviewedTile extends StatelessWidget {
  const _ReviewedTile({required this.request});

  final JoinRequestModel request;

  @override
  Widget build(BuildContext context) {
    final name = _displayName(request);
    final (label, color) = switch (request.status) {
      JoinRequestStatus.approved => (
        context.tr('joinApprovedLabel'),
        AppColors.success,
      ),
      JoinRequestStatus.rejected => (
        context.tr('joinRejectedLabel'),
        AppColors.error,
      ),
      _ => (context.tr('joinCancelledLabel'), AppColors.gray500),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Text(
              _initial(name),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.gray800),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
