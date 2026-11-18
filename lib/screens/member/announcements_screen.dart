import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/communication_controller.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';

/// What the choir's leaders have published, newest first. Read only.
class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String? _choirId() {
    final choirs = context.read<ChoirController>();
    return choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
  }

  Future<void> _load() async {
    final choirId = _choirId();
    if (choirId == null) return;
    await context.read<CommunicationController>().loadMessages(
      choirId: choirId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthController>().currentUser?.id ?? '';
    final controller = context.watch<CommunicationController>();
    final items = announcementsForMember(controller.messages, userId);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('portalAnnouncements'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: controller.isLoading && items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Column(
                            children: [
                              Icon(
                                Icons.campaign_outlined,
                                size: 56,
                                color: AppColors.gray400.withValues(alpha: 0.8),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                context.tr('portalAnnouncementsNone'),
                                style: const TextStyle(
                                  color: AppColors.gray500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final message in items)
                        _AnnouncementCard(message: message),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Announcements, reminders and urgent notices meant for this member;
/// leaders' discussions are not shown.
List<MessageModel> announcementsForMember(
  List<MessageModel> messages,
  String userId,
) => messages
    .where(
      (m) =>
          m.type != 'discussion' &&
          (m.recipients.isEmpty || m.recipients.contains(userId)),
    )
    .toList();

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.message});

  final MessageModel message;

  @override
  Widget build(BuildContext context) {
    final urgent = message.type == 'urgent';
    final color = urgent ? AppColors.error : AppColors.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: color, width: 4)),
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
            message.subject,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${message.senderName}  ·  ${DateFormat.yMMMd().format(message.createdAt)}',
            style: const TextStyle(color: AppColors.gray500, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(message.content),
        ],
      ),
    );
  }
}
