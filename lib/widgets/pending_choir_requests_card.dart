import 'package:flutter/material.dart';

import '../screens/choirs/choir_requests_screen.dart';
import '../services/choir_registration_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'custom_widgets.dart';

/// Dashboard card for account Admins: how many choirs are waiting to be
/// registered. Shows nothing when none are.
class PendingChoirRequestsCard extends StatefulWidget {
  const PendingChoirRequestsCard({super.key});

  @override
  State<PendingChoirRequestsCard> createState() =>
      _PendingChoirRequestsCardState();
}

class _PendingChoirRequestsCardState extends State<PendingChoirRequestsCard> {
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final n = await ChoirRegistrationService().pendingCount();
    if (!mounted) return;
    setState(() => _count = n);
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChoirRequestsScreen()),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_count == 0) return const SizedBox.shrink();
    return GlassCard(
      margin: const EdgeInsets.only(top: 16),
      onTap: _open,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.church_rounded, color: AppColors.warning),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('crQueueTitle'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.gray800,
                  ),
                ),
                Text(
                  '$_count ${context.tr('crWaiting').toLowerCase()}',
                  style: const TextStyle(color: AppColors.gray600),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.gray400),
        ],
      ),
    );
  }
}
