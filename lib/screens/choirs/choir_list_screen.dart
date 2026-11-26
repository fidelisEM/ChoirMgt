import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/choir_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/choir_search.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';
import 'choir_detail_screen.dart';
import 'choir_locations_screen.dart';
import 'create_choir_screen.dart';
import 'edit_choir_screen.dart';
import 'join_requests_screen.dart';

/// The choirs a person can see, with search, a filter for inactive ones, and
/// the actions they are allowed to take on each.
class ChoirListScreen extends StatefulWidget {
  const ChoirListScreen({super.key});

  @override
  State<ChoirListScreen> createState() => _ChoirListScreenState();
}

class _ChoirListScreenState extends State<ChoirListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'all'; // all, active, inactive

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadChoirs());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadChoirs() async {
    final auth = context.read<AuthController>();
    final user = auth.currentUser;
    if (user == null) return;
    await context.read<ChoirController>().loadChoirs(
      userId: user.id,
      adminView: auth.isAdmin,
    );
  }

  // ------------------------------------------------------------ who may do what
  bool _isOwner(ChoirModel choir, AuthController auth) =>
      auth.isAdmin ||
      choir.adminId == auth.currentUser?.id ||
      choir.leaderId == auth.currentUser?.id;

  /// Edit the choir, switch it on or off: its admin and leader, account
  /// Admins, and anyone whose role lets them manage its members.
  bool _canEdit(ChoirModel choir, AuthController auth) =>
      _isOwner(choir, auth) ||
      context.read<MyChoirPermissions>().can(
        ChoirPermission.manageMembers,
        choir.id,
      );

  bool _canSeeRequests(ChoirModel choir) => context
      .read<MyChoirPermissions>()
      .can(ChoirPermission.approveJoinRequests, choir.id);

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('choirs'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: Consumer2<ChoirController, AuthController>(
            builder: (context, choirController, auth, child) {
              final all = choirController.choirs;

              if (choirController.isLoading && all.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (choirController.errorMessage != null && all.isEmpty) {
                return _buildError(choirController);
              }

              final shown =
                  [
                    for (final c in all)
                      if (choirMatchesQuery(c, _searchController.text) &&
                          (_filter == 'all' ||
                              (_filter == 'active') == c.isActive))
                        c,
                  ]..sort((a, b) {
                    // Inactive choirs go last, then by name.
                    if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
                    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
                  });
              final hasInactive = all.any((c) => !c.isActive);

              return RefreshIndicator(
                onRefresh: _loadChoirs,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    if (choirController.isLoading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: LinearProgressIndicator(),
                      ),
                    HeroHeader(
                      icon: Icons.music_note_rounded,
                      title: context.tr('choirs'),
                      subtitle: context.tr('choirListSubtitle'),
                      stats: [
                        HeroStat('${all.length}', context.tr('choirs')),
                        HeroStat(
                          '${all.fold<int>(0, (n, c) => n + c.memberCount)}',
                          context.tr('members'),
                        ),
                        HeroStat(
                          '${all.where((c) => c.isActive).length}',
                          context.tr('active'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: context.tr('choirSearchHint'),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () =>
                                    setState(_searchController.clear),
                              ),
                      ),
                    ),
                    if (hasInactive) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final f in const ['all', 'active', 'inactive'])
                            ChoiceChip(
                              label: Text(context.tr('chFilter_$f')),
                              selected: _filter == f,
                              onSelected: (_) => setState(() => _filter = f),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (shown.isEmpty)
                      _buildEmpty(auth, searching: all.isNotEmpty)
                    else
                      for (final choir in shown) _buildChoirCard(choir, auth),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      floatingActionButton: Consumer<AuthController>(
        builder: (context, auth, child) {
          if (!auth.isAdmin) return const SizedBox.shrink();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'choir_locations',
                backgroundColor: const Color(0xFF38BDF8),
                onPressed: () => Get.to(() => const ChoirLocationsScreen()),
                tooltip: context.tr('clTitle'),
                child: const Icon(Icons.travel_explore, color: Colors.white),
              ),
              const SizedBox(height: 12),
              FloatingActionButton(
                heroTag: 'choir_create',
                backgroundColor: AppColors.primary,
                onPressed: _openCreate,
                tooltip: context.tr('choirCreateNewTooltip'),
                child: const Icon(Icons.add, color: Colors.white),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildError(ChoirController controller) {
    // The technical message is in the log; the person gets plain words.
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 56, color: AppColors.error),
            const SizedBox(height: 16),
            Text(
              context.tr('choirLoadError'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('choirLoadErrorHelp'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.gray500),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                controller.clearError();
                _loadChoirs();
              },
              child: Text(context.tr('retry')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(AuthController auth, {required bool searching}) {
    return Column(
      children: [
        EmptyState(
          icon: Icons.music_note_outlined,
          text: searching
              ? context.tr('choirTryDifferentSearch')
              : context.tr('choirCreateFirstPrompt'),
        ),
        if (!searching && auth.isAdmin)
          FilledButton.icon(
            onPressed: _openCreate,
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('choirCreateButton')),
          ),
      ],
    );
  }

  Widget _buildChoirCard(ChoirModel choir, AuthController auth) {
    final place = choirPlace(choir);
    final hasImage = (choir.imageUrl ?? '').isNotEmpty;
    final canEdit = _canEdit(choir, auth);
    final canRequests = _canSeeRequests(choir);

    return Opacity(
      opacity: choir.isActive ? 1 : 0.65,
      child: SoftCard(
        padding: const EdgeInsets.all(14),
        onTap: () => Get.to(() => ChoirDetailScreen(choir: choir)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: hasImage
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(
                            choir.imageUrl!,
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.music_note,
                                  color: AppColors.primary,
                                ),
                          ),
                        )
                      : const Icon(Icons.music_note, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choir.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.gray800,
                        ),
                      ),
                      if (choir.code != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          choir.code!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                      if (place.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              Icons.place_outlined,
                              size: 14,
                              color: AppColors.gray500,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                place,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.gray600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (choir.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          choir.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.gray500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (canEdit || canRequests || auth.isAdmin)
                  PopupMenuButton<String>(
                    onSelected: (v) => _handleAction(choir, v),
                    itemBuilder: (context) => [
                      if (canRequests)
                        _menuItem(
                          'requests',
                          Icons.how_to_reg,
                          context.tr('joinRequests'),
                        ),
                      if (canEdit)
                        _menuItem('edit', Icons.edit, context.tr('edit')),
                      if (canEdit)
                        _menuItem(
                          choir.isActive ? 'deactivate' : 'reactivate',
                          choir.isActive
                              ? Icons.pause_circle_outline
                              : Icons.play_circle_outline,
                          choir.isActive
                              ? context.tr('chDeactivate')
                              : context.tr('chReactivate'),
                        ),
                      if (auth.isAdmin)
                        _menuItem(
                          'delete',
                          Icons.delete_outline,
                          context.tr('delete'),
                          color: AppColors.error,
                        ),
                    ],
                  )
                else
                  const Icon(Icons.chevron_right, color: AppColors.gray400),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                StatusPill(
                  '${choir.memberCount} ${context.tr('choirMembersSuffix')}',
                  AppColors.primary,
                ),
                const SizedBox(width: 8),
                StatusPill(
                  choir.isActive
                      ? context.tr('active')
                      : context.tr('inactive'),
                  choir.isActive ? AppColors.success : AppColors.warning,
                ),
                if (choir.code == null && canEdit) ...[
                  const SizedBox(width: 8),
                  StatusPill(context.tr('chNoCode'), AppColors.gray500),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) => PopupMenuItem(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    ),
  );

  // -------------------------------------------------------------- actions
  Future<void> _openCreate() async {
    await Get.to(() => const CreateChoirScreen());
    await _loadChoirs();
  }

  Future<void> _handleAction(ChoirModel choir, String action) async {
    switch (action) {
      case 'requests':
        Get.to(
          () => JoinRequestsScreen(choirId: choir.id, choirName: choir.name),
        );
      case 'edit':
        final result = await Get.to(() => EditChoirScreen(choir: choir));
        if (result == true) await _loadChoirs();
      case 'deactivate':
        await _deactivate(choir);
      case 'reactivate':
        await _setActive(choir, true);
      case 'delete':
        await _confirmDelete(choir);
    }
  }

  Future<void> _deactivate(ChoirModel choir) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('chDeactivateTitle')),
        content: Text('${choir.name}\n\n${context.tr('chDeactivateBody')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('chDeactivate')),
          ),
        ],
      ),
    );
    if (go == true) await _setActive(choir, false);
  }

  Future<void> _setActive(ChoirModel choir, bool active) async {
    final ok = await context.read<ChoirController>().setChoirActive(
      choir.id,
      active,
    );
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccessSnackbar(
        context.tr(active ? 'chReactivated' : 'chDeactivated'),
      );
    } else {
      Helpers.showErrorSnackbar(context.tr('chChangeFailed'));
    }
  }

  /// Deleting is for good, so it says what goes with the choir and asks for
  /// its name. Deactivating is offered first as the usual choice.
  Future<void> _confirmDelete(ChoirModel choir) async {
    final impact = await ChoirService().deletionImpact(choir.id);
    if (!mounted) return;

    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final typed = TextEditingController();
        return StatefulBuilder(
          builder: (context, setState) {
            final matches = typed.text.trim() == choir.name.trim();
            return AlertDialog(
              title: Text(context.tr('chDeleteWarnTitle')),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choir.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Text(context.tr('chDeleteWarnBody')),
                      const SizedBox(height: 8),
                      if (impact.isEmpty)
                        Text(context.tr('chImpactNone'))
                      else
                        for (final e in impact.entries)
                          Text(
                            '•  ${e.value} ${context.tr('chImpact_${e.key}')}',
                          ),
                      const SizedBox(height: 12),
                      Text(
                        context.tr('chDeleteAdvice'),
                        style: const TextStyle(
                          color: AppColors.gray600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: typed,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: context.tr('chDeleteTypeName'),
                          hintText: choir.name,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(context.tr('cancel')),
                ),
                if (choir.isActive)
                  OutlinedButton(
                    onPressed: () => Navigator.pop(dialogContext, 'deactivate'),
                    child: Text(context.tr('chDeactivateInstead')),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                  ),
                  onPressed: matches
                      ? () => Navigator.pop(dialogContext, 'delete')
                      : null,
                  child: Text(context.tr('chDeleteForever')),
                ),
              ],
            );
          },
        );
      },
    );
    if (!mounted || choice == null) return;

    if (choice == 'deactivate') {
      await _setActive(choir, false);
      return;
    }

    final controller = context.read<ChoirController>();
    final ok = await controller.deleteChoir(choir.id);
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('choirDeletedMessage'));
    } else {
      controller.clearError();
      Helpers.showErrorSnackbar(context.tr('choirDeleteFailedMessage'));
    }
  }
}
