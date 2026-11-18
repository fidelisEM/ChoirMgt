import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../theme/music_library_theme.dart';
import '../../utils/app_translations.dart';
import '../../utils/logger.dart';
import 'choir_detail_screen.dart';
import 'create_choir_screen.dart';
import 'edit_choir_screen.dart';
import 'join_requests_screen.dart';
import 'join_requests_screen.dart';
import '../../widgets/page_column.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../utils/choir_permissions.dart';

class ChoirListScreen extends StatefulWidget {
  const ChoirListScreen({super.key});

  @override
  State<ChoirListScreen> createState() => _ChoirListScreenState();
}

class _ChoirListScreenState extends State<ChoirListScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadChoirs();
    });
  }

  void _loadChoirs() {
    final authController = Provider.of<AuthController>(context, listen: false);
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );

    if (authController.currentUser != null) {
      choirController.loadChoirs(
        userId: authController.currentUser!.id,
        adminView: authController.isAdmin,
      );
    }
  }

  void _searchChoirs(String query) {
    Logger.debug('Search called with query: "$query"');
    // Just trigger a rebuild - filtering will be done in the build method
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MusicLibraryColors.background,
      appBar: AppBar(
        backgroundColor: MusicLibraryColors.card,
        foregroundColor: MusicLibraryColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          context.tr('choirs'),
          style: mlText(size: 17, weight: FontWeight.w700),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: MusicLibraryColors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: MusicLibraryColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search,
                    size: 18,
                    color: MusicLibraryColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      style: mlText(size: 14),
                      decoration: InputDecoration(
                        hintText: context.tr('choirSearchHint'),
                        hintStyle: mlText(
                          size: 14,
                          color: MusicLibraryColors.textSecondary,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onChanged: _searchChoirs,
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: MusicLibraryColors.textSecondary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: MusicLibraryColors.backgroundGradient,
        ),
        child: PageColumn(
          child: Consumer2<ChoirController, AuthController>(
            builder: (context, choirController, authController, child) {
              if (choirController.isLoading) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: MusicLibraryColors.primary,
                  ),
                );
              }

              if (choirController.errorMessage != null) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 56,
                        color: MusicLibraryColors.danger,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.tr('choirLoadError'),
                        style: mlText(size: 16, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          choirController.errorMessage!,
                          style: mlText(
                            size: 13,
                            color: MusicLibraryColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MusicLibraryColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          choirController.clearError();
                          _loadChoirs();
                        },
                        child: Text(context.tr('retry')),
                      ),
                    ],
                  ),
                );
              }

              // Filter choirs based on search query
              final allChoirs = choirController.choirs;

              final choirs = _searchController.text.isEmpty
                  ? allChoirs
                  : allChoirs.where((choir) {
                      final query = _searchController.text.toLowerCase();
                      return choir.name.toLowerCase().contains(query) ||
                          choir.description.toLowerCase().contains(query);
                    }).toList();

              if (choirs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.music_note_outlined,
                        size: 56,
                        color: MusicLibraryColors.textSecondary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.tr('choirNoneFound'),
                        style: mlText(size: 16, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _searchController.text.isEmpty
                            ? context.tr('choirCreateFirstPrompt')
                            : context.tr('choirTryDifferentSearch'),
                        style: mlText(
                          size: 13,
                          color: MusicLibraryColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      if (_searchController.text.isEmpty &&
                          authController.isAdmin) ...[
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: MusicLibraryColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => _showCreateChoirDialog(context),
                          icon: const Icon(Icons.add, size: 18),
                          label: Text(context.tr('choirCreateButton')),
                        ),
                      ],
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                color: MusicLibraryColors.primary,
                onRefresh: () async => _loadChoirs(),
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 128,
                    vertical: 20,
                  ),
                  itemCount: choirs.length,
                  itemBuilder: (context, index) {
                    final choir = choirs[index];
                    return _buildChoirCard(context, choir, authController);
                  },
                ),
              );
            },
          ),
        ),
      ),
      floatingActionButton: Consumer<AuthController>(
        builder: (context, authController, child) {
          if (!authController.isAdmin) return const SizedBox.shrink();

          return FloatingActionButton(
            backgroundColor: MusicLibraryColors.primary,
            onPressed: () => _showCreateChoirDialog(context),
            tooltip: context.tr('choirCreateNewTooltip'),
            child: const Icon(Icons.add, color: Colors.white),
          );
        },
      ),
    );
  }

  Widget _buildChoirCard(
    BuildContext context,
    ChoirModel choir,
    AuthController authController,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _navigateToChoirDetail(choir),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: MusicLibraryColors.primary.withValues(
                          alpha: 0.08,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: choir.imageUrl != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                choir.imageUrl!,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                                  return const Icon(
                                    Icons.music_note,
                                    color: MusicLibraryColors.primary,
                                    size: 22,
                                  );
                                },
                              ),
                            )
                          : const Icon(
                              Icons.music_note,
                              color: MusicLibraryColors.primary,
                              size: 22,
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            choir.name,
                            style: mlText(size: 15, weight: FontWeight.w700),
                          ),
                          if (choir.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              choir.description,
                              style: mlText(
                                size: 13,
                                color: MusicLibraryColors.textSecondary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildInfoChip(
                      icon: Icons.people,
                      label:
                          '${choir.memberCount} ${context.tr('choirMembersSuffix')}',
                      color: MusicLibraryColors.primary,
                    ),
                    const SizedBox(width: 8),
                    if (choir.isActive)
                      _buildInfoChip(
                        icon: Icons.check_circle,
                        label: context.tr('active'),
                        color: MusicLibraryColors.success,
                      )
                    else
                      _buildInfoChip(
                        icon: Icons.pause_circle,
                        label: context.tr('inactive'),
                        color: MusicLibraryColors.warning,
                      ),
                    const Spacer(),
                    if (authController.isAdmin ||
                        choir.adminId == authController.currentUser?.id ||
                        choir.leaderId == authController.currentUser?.id ||
                        context.read<MyChoirPermissions>().can(
                          ChoirPermission.approveJoinRequests,
                          choir.id,
                        ))
                      PopupMenuButton<String>(
                        onSelected: (value) =>
                            _handleChoirAction(context, choir, value),
                        itemBuilder: (context) => [
                          if (context.read<MyChoirPermissions>().can(
                            ChoirPermission.approveJoinRequests,
                            choir.id,
                          ))
                            PopupMenuItem(
                              value: 'requests',
                              child: Row(
                                children: [
                                  const Icon(Icons.how_to_reg, size: 16),
                                  const SizedBox(width: 8),
                                  Text(context.tr('joinRequests')),
                                ],
                              ),
                            ),
                          if (authController.isAdmin ||
                              choir.adminId == authController.currentUser?.id ||
                              choir.leaderId == authController.currentUser?.id)
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  const Icon(Icons.edit, size: 16),
                                  const SizedBox(width: 8),
                                  Text(context.tr('edit')),
                                ],
                              ),
                            ),
                          if (authController.isAdmin)
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.delete,
                                    size: 16,
                                    color: MusicLibraryColors.danger,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    context.tr('delete'),
                                    style: mlText(
                                      size: 14,
                                      color: MusicLibraryColors.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        child: const Icon(
                          Icons.more_vert,
                          color: MusicLibraryColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: mlText(size: 11, color: color, weight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  void _showCreateChoirDialog(BuildContext context) {
    Get.to(() => const CreateChoirScreen())?.then((_) => _loadChoirs());
  }

  void _navigateToChoirDetail(ChoirModel choir) {
    Get.to(() => ChoirDetailScreen(choir: choir));
  }

  void _handleChoirAction(
    BuildContext context,
    ChoirModel choir,
    String action,
  ) {
    switch (action) {
      case 'requests':
        Get.to(
          () => JoinRequestsScreen(choirId: choir.id, choirName: choir.name),
        );
        break;
      case 'requests':
        Get.to(
          () => JoinRequestsScreen(choirId: choir.id, choirName: choir.name),
        );
        break;
      case 'edit':
        Get.to(() => EditChoirScreen(choir: choir))?.then((result) {
          if (result == true) {
            _loadChoirs();
          }
        });
        break;
      case 'delete':
        _showDeleteConfirmation(context, choir);
        break;
    }
  }

  void _showDeleteConfirmation(BuildContext context, ChoirModel choir) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('choirDeleteTitle')),
        content: Text(
          '${context.tr('choirDeleteConfirmPrefix')} "${choir.name}"${context.tr('choirDeleteConfirmSuffix')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _deleteChoir(choir);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: MusicLibraryColors.danger,
            ),
            child: Text(
              context.tr('delete'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _deleteChoir(ChoirModel choir) async {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final success = await choirController.deleteChoir(choir.id);

    if (success) {
      Get.snackbar(
        context.tr('choirSuccessTitle'),
        context.tr('choirDeletedMessage'),
        backgroundColor: MusicLibraryColors.success,
        colorText: Colors.white,
      );
    } else {
      Get.snackbar(
        context.tr('error'),
        choirController.errorMessage ?? context.tr('choirDeleteFailedMessage'),
        backgroundColor: MusicLibraryColors.danger,
        colorText: Colors.white,
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
