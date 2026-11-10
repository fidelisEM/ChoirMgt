import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import '../../controllers/auth_controller.dart';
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
      appBar: AppBar(title: Text('${context.tr('joinRequests')} · $choirName')),
      body: controller.isLoading && controller.requests.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => controller.loadChoirRequests(choirId),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (controller.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        controller.errorMessage!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  if (pending.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: Text(context.tr('joinNoPending'))),
                    ),
                  for (final request in pending) _PendingTile(request: request),
                  if (reviewed.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      context.tr('joinReviewed'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    for (final request in reviewed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          request.userName.isEmpty
                              ? request.userEmail
                              : request.userName,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(
                          request.status == JoinRequestStatus.approved
                              ? context.tr('joinApprovedLabel')
                              : request.status == JoinRequestStatus.rejected
                              ? context.tr('joinRejectedLabel')
                              : context.tr('joinCancelledLabel'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.request});

  final JoinRequestModel request;

  Future<void> _decide(BuildContext context, {required bool approve}) async {
    final controller = context.read<JoinRequestController>();
    final reviewerId = context.read<AuthController>().currentUser?.id ?? '';
    final okText = context.tr(
      approve ? 'joinApprovedMessage' : 'joinRejectedMessage',
    );
    final failText = context.tr('joinActionFailed');

    final ok = approve
        ? await controller.approve(request, reviewerId)
        : await controller.reject(request, reviewerId);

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
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.userName.isEmpty ? request.userEmail : request.userName,
              style: Theme.of(context).textTheme.titleMedium,
              overflow: TextOverflow.ellipsis,
            ),
            if (request.userEmail.isNotEmpty)
              Text(request.userEmail, overflow: TextOverflow.ellipsis),
            if (request.userPhone.isNotEmpty) Text(request.userPhone),
            if ((request.message ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(request.message!),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => _decide(context, approve: true),
                  icon: const Icon(Icons.check),
                  label: Text(context.tr('joinApprove')),
                ),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _decide(context, approve: false),
                  icon: const Icon(Icons.close),
                  label: Text(context.tr('joinReject')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
