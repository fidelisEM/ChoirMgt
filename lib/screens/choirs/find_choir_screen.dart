import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/join_request_controller.dart';
import '../../models/models.dart';
import '../../services/choir_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';
import 'request_choir_screen.dart';

/// Lets a signed-in person look for a choir and ask to join it.
class FindChoirScreen extends StatelessWidget {
  const FindChoirScreen({super.key, required this.controller});

  /// Shared with the dashboard card, so it updates when a request is sent.
  final JoinRequestController controller;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: controller,
      child: const _FindChoirView(),
    );
  }
}

class _FindChoirView extends StatefulWidget {
  const _FindChoirView();

  @override
  State<_FindChoirView> createState() => _FindChoirViewState();
}

class _FindChoirViewState extends State<_FindChoirView> {
  final _searchController = TextEditingController();
  List<ChoirModel> _choirs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Opens the request form, with the search text as the choir's name.
  void _requestRegistration() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            RequestChoirScreen(nameHint: _searchController.text.trim()),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id;
    final controller = context.read<JoinRequestController>();
    final choirs = await ChoirService().getAllChoirs();
    if (userId != null) await controller.loadMyRequests(userId);
    if (!mounted) return;
    setState(() {
      _choirs = choirs.where((c) => c.isActive).toList();
      _loading = false;
    });
  }

  Future<void> _request(ChoirModel choir) async {
    final userId = context.read<AuthController>().currentUser?.id;
    if (userId == null) return;
    final controller = context.read<JoinRequestController>();
    final messageController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(choir.name),
        content: TextField(
          controller: messageController,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: dialogContext.tr('joinMessageHint'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(dialogContext.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(dialogContext.tr('joinRequestToJoin')),
          ),
        ],
      ),
    );
    final message = messageController.text.trim();
    messageController.dispose();
    if (confirmed != true || !mounted) return;

    final sentText = context.tr('joinRequestSent');
    final alreadyText = context.tr('joinRequestAlready');
    final failedText = context.tr('joinRequestNotSent');

    final outcome = await controller.requestToJoin(
      choirId: choir.id,
      userId: userId,
      message: message.isEmpty ? null : message,
    );

    final ok = outcome == JoinOutcome.sent;
    Get.snackbar(
      ok
          ? sentText
          : outcome == JoinOutcome.failed
          ? failedText
          : alreadyText,
      choir.name,
      backgroundColor: ok ? AppColors.success : AppColors.error,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<JoinRequestController>();
    final query = _searchController.text.trim().toLowerCase();
    final shown = _choirs
        .where((c) => query.isEmpty || c.name.toLowerCase().contains(query))
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('joinFindChoirTitle'))),
      body: Container(
        decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: context.tr('joinSearchHint'),
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: AppColors.surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : shown.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off,
                              size: 48,
                              color: AppColors.gray400,
                            ),
                            const SizedBox(height: 8),
                            Text(context.tr('joinNoChoirsFound')),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _requestRegistration,
                              icon: const Icon(Icons.add_business_outlined),
                              label: Text(context.tr('crRequestMine')),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: shown.length + 1,
                        itemBuilder: (context, index) => index == shown.length
                            ? Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Center(
                                  child: TextButton(
                                    onPressed: _requestRegistration,
                                    child: Text(context.tr('crNotListed')),
                                  ),
                                ),
                              )
                            : _ChoirTile(
                                choir: shown[index],
                                isMember: controller.myChoirIds.contains(
                                  shown[index].id,
                                ),
                                isPending: controller.hasPendingFor(
                                  shown[index].id,
                                ),
                                onRequest: () => _request(shown[index]),
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoirTile extends StatelessWidget {
  const _ChoirTile({
    required this.choir,
    required this.isMember,
    required this.isPending,
    required this.onRequest,
  });

  final ChoirModel choir;
  final bool isMember;
  final bool isPending;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final initial = choir.name.trim().isEmpty
        ? '♪'
        : choir.name.trim()[0].toUpperCase();
    final place = (choir.location ?? '').trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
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
          CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.primary.withValues(alpha: 0.12),
            child: Text(
              initial,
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
                  choir.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                if (place.isNotEmpty)
                  Text(
                    place,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.gray500, fontSize: 13),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (isMember)
            _StatusPill(
              label: context.tr('joinMemberLabel'),
              color: AppColors.success,
            )
          else if (isPending)
            _StatusPill(
              label: context.tr('joinPendingLabel'),
              color: AppColors.warning,
            )
          else if (!choir.acceptsRequests)
            Flexible(
              child: _StatusPill(
                label: context.tr('chRelClosed'),
                color: AppColors.gray500,
              ),
            )
          else
            FilledButton.tonal(
              onPressed: onRequest,
              child: Text(context.tr('joinRequestToJoin')),
            ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
