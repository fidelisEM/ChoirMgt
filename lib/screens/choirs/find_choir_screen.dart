import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/join_request_controller.dart';
import '../../models/models.dart';
import '../../services/choir_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';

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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: context.tr('joinSearchHint'),
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : shown.isEmpty
                ? Center(child: Text(context.tr('joinNoChoirsFound')))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final choir = shown[index];
                      final isMember = controller.myChoirIds.contains(choir.id);
                      final isPending = controller.hasPendingFor(choir.id);
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.music_note),
                        title: Text(
                          choir.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: isMember
                            ? Text(context.tr('joinMemberLabel'))
                            : isPending
                            ? Text(context.tr('joinPendingLabel'))
                            : OutlinedButton(
                                onPressed: () => _request(choir),
                                child: Text(context.tr('joinRequestToJoin')),
                              ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
