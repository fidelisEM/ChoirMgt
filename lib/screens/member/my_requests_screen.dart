import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../services/member_request_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/request_updates.dart';
import '../../widgets/page_column.dart';
import '../../widgets/request_dialog.dart';
import 'member_requests_screen.dart';
import 'request_thread_screen.dart';
import 'new_request_screen.dart';
import '../../widgets/ui_kit.dart';

/// Everything the member has asked their leaders, with the status and the
/// answers. Only their own requests are ever returned.
class MyRequestsScreen extends StatefulWidget {
  const MyRequestsScreen({super.key});

  @override
  State<MyRequestsScreen> createState() => _MyRequestsScreenState();
}

class _MyRequestsScreenState extends State<MyRequestsScreen> {
  List<MemberRequestModel> _requests = [];
  Map<String, DateTime> _seen = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final rows = await MemberRequestService().mine(userId);
    final seen = await RequestUpdates.loadSeen();
    if (!mounted) return;
    setState(() {
      _requests = rows;
      _seen = seen;
      _loading = false;
    });
  }

  Future<void> _new(MemberRequestType type) async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => NewRequestScreen(type: type)),
    );
    if (sent == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final fresh = RequestUpdates.unseen(
      _requests,
      _seen,
    ).map((r) => r.id).toSet();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('reqMyRequests')),
        actions: [
          PopupMenuButton<MemberRequestType>(
            tooltip: context.tr('reqNew'),
            icon: const Icon(Icons.add_circle_outline),
            onSelected: _new,
            itemBuilder: (context) => [
              for (final type in const [
                MemberRequestType.prayer,
                MemberRequestType.welfare,
                MemberRequestType.feedback,
              ])
                PopupMenuItem(
                  value: type,
                  child: Text(memberRequestTypeLabel(context, type)),
                ),
            ],
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      HeroHeader(
                        icon: Icons.forum_rounded,
                        title: context.tr('reqMyRequests'),
                        subtitle: context.tr('reqAskAnything'),
                        stats: [
                          HeroStat('${_requests.length}', context.tr('reqAll')),
                          HeroStat(
                            '${_requests.where((r) => r.isOpen).length}',
                            context.tr('reqOpen'),
                          ),
                          HeroStat(
                            '${fresh.length}',
                            context.tr('reqNewAnswer'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_requests.isEmpty)
                        EmptyState(
                          icon: Icons.mark_email_read_outlined,
                          text: context.tr('reqNoneYet'),
                        ),
                      for (final request in _requests)
                        _Tile(
                          request: request,
                          hasUpdate: fresh.contains(request.id),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    RequestThreadScreen(request: request),
                              ),
                            );
                            await _load();
                          },
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.request,
    required this.hasUpdate,
    required this.onTap,
  });

  final MemberRequestModel request;
  final bool hasUpdate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = requestStatusColor(request.status);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          memberRequestTypeLabel(context, request.type),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.gray800,
                          ),
                        ),
                      ),
                      if (hasUpdate) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            context.tr('reqNewAnswer'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    request.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.gray500),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateFormat.yMMMd().format(request.createdAt),
                    style: const TextStyle(
                      color: AppColors.gray400,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                requestStatusLabel(context, request.status),
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
