import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../models/models.dart';
import '../screens/member/member_requests_screen.dart';
import '../services/member_request_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'custom_widgets.dart';

/// Dashboard card for leaders: how many member requests are waiting for them.
/// Shows nothing when there are none.
class MemberRequestsCard extends StatefulWidget {
  const MemberRequestsCard({super.key, required this.choirs});

  final List<ChoirModel> choirs;

  @override
  State<MemberRequestsCard> createState() => _MemberRequestsCardState();
}

class _MemberRequestsCardState extends State<MemberRequestsCard> {
  int _open = 0;
  int _urgent = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MemberRequestsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.choirs.map((c) => c.id).join(',');
    final now = widget.choirs.map((c) => c.id).join(',');
    if (before != now) _load();
  }

  Future<void> _load() async {
    final rows = await MemberRequestService().forStaff(
      widget.choirs.map((c) => c.id).toList(),
    );
    if (!mounted) return;
    final waiting = rows.where((r) => r.needsAction);
    setState(() {
      _open = waiting.length;
      _urgent = waiting.where((r) => r.urgent).length;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_open == 0 || widget.choirs.isEmpty) return const SizedBox.shrink();
    return GlassCard(
      onTap: () async {
        await Get.to(() => MemberRequestsScreen(choirs: widget.choirs));
        await _load();
      },
      child: Row(
        children: [
          const Icon(Icons.mark_email_unread_rounded, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              context.tr('reqWaiting'),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.gray800,
              ),
            ),
          ),
          if (_urgent > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.error,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$_urgent ${context.tr('reqUrgent')}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$_open',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
