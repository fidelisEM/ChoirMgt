import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/models.dart';
import '../screens/choirs/join_requests_screen.dart';
import '../services/join_request_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'custom_widgets.dart';

/// Dashboard card for admins and leaders: which of their choirs have people
/// waiting to join. Shows nothing when no one is waiting.
class PendingRequestsCard extends StatefulWidget {
  const PendingRequestsCard({super.key, required this.choirs});

  final List<ChoirModel> choirs;

  @override
  State<PendingRequestsCard> createState() => _PendingRequestsCardState();
}

class _PendingRequestsCardState extends State<PendingRequestsCard> {
  Map<String, int> _counts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PendingRequestsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.choirs.map((c) => c.id).join(',');
    final now = widget.choirs.map((c) => c.id).join(',');
    if (before != now) _load();
  }

  Future<void> _load() async {
    final counts = await JoinRequestService().getPendingCounts(
      widget.choirs.map((c) => c.id).toList(),
    );
    if (!mounted) return;
    setState(() => _counts = counts);
  }

  Future<void> _open(ChoirModel choir) async {
    await Get.to(
      () => JoinRequestsScreen(choirId: choir.id, choirName: choir.name),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = widget.choirs
        .where((c) => (_counts[c.id] ?? 0) > 0)
        .toList();
    if (waiting.isEmpty) return const SizedBox.shrink();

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
                  color: AppColors.warning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.person_add_alt_1,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.tr('joinPendingRequests'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.gray800,
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('joinRefresh'),
                onPressed: _load,
                icon: const Icon(Icons.refresh, color: AppColors.gray500),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final choir in waiting)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => _open(choir),
              title: Text(
                choir.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_counts[choir.id]}',
                      style: const TextStyle(
                        color: AppColors.warning,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.gray400),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
