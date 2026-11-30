import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/notification_controller.dart';
import '../../models/inapp_notification.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/notification_info.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';
import '../../utils/account_roles.dart';

/// The person's notifications, newest first. Tapping one marks it read and
/// pops with the dashboard tab it belongs to (or null). Swipe to delete.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  String _body(BuildContext context, AppNotification n) {
    // Names and subjects come as written; the heading is translated. A role
    // change carries the role's stored name, shown here in the person's
    // language.
    if (n.kind == 'role_changed') {
      final role = roleFromName(n.body);
      if (role != null) return context.tr(accountRoleLabelKey(role));
    }
    return n.body;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NotificationController>();
    final items = controller.items;
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('notifications')),
        actions: [
          if (controller.unread > 0)
            TextButton(
              onPressed: controller.markAllRead,
              child: Text(context.tr('ntMarkAllRead')),
            ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: RefreshIndicator(
            onRefresh: controller.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (items.isEmpty)
                  controller.loading
                      ? const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : EmptyState(
                          icon: Icons.notifications_none,
                          text: context.tr('ntEmpty'),
                        ),
                for (final n in items)
                  Dismissible(
                    key: ValueKey(n.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        color: AppColors.error,
                      ),
                    ),
                    onDismissed: (_) => controller.remove(n),
                    child: SoftCard(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      accent: n.isRead ? null : AppColors.primary,
                      onTap: () {
                        controller.markRead(n);
                        final tab = notificationTab(n.kind);
                        if (tab != null) Navigator.of(context).pop(tab);
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              notificationIcon(n.kind),
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (n.kind == 'message' ||
                                              n.kind == 'contribution') &&
                                          n.title.isNotEmpty
                                      ? n.title
                                      : context.tr(
                                          notificationTitleKey(n.kind),
                                        ),
                                  style: TextStyle(
                                    fontWeight: n.isRead
                                        ? FontWeight.w500
                                        : FontWeight.w700,
                                    color: AppColors.gray800,
                                  ),
                                ),
                                if (n.body.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      _body(context, n),
                                      style: const TextStyle(
                                        color: AppColors.gray600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            notificationTime(n.createdAt, now),
                            style: const TextStyle(
                              color: AppColors.gray500,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
