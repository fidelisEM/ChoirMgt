import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../screens/member/my_requests_screen.dart';
import '../services/member_request_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../utils/request_updates.dart';
import 'custom_widgets.dart';

/// Dashboard entry to a member's own requests, with a badge when leaders have
/// answered something they have not read yet.
class MyRequestsCard extends StatefulWidget {
  const MyRequestsCard({super.key});

  @override
  State<MyRequestsCard> createState() => _MyRequestsCardState();
}

class _MyRequestsCardState extends State<MyRequestsCard> {
  int _total = 0;
  int _updates = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final rows = await MemberRequestService().mine(userId);
    final seen = await RequestUpdates.loadSeen();
    if (!mounted) return;
    setState(() {
      _total = rows.length;
      _updates = RequestUpdates.unseen(rows, seen).length;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MyRequestsScreen()),
        );
        await _load();
      },
      child: Row(
        children: [
          const Icon(Icons.forum_rounded, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('reqMyRequests'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                Text(
                  _total == 0 ? context.tr('reqAskAnything') : '$_total',
                  style: const TextStyle(
                    color: AppColors.gray500,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (_updates > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.error,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$_updates ${context.tr('reqNewAnswer')}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          const Icon(Icons.chevron_right, color: AppColors.gray400),
        ],
      ),
    );
  }
}
