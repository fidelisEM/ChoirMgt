import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/member_controller.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../utils/choir_permissions.dart';

class MemberRolesScreen extends StatefulWidget {
  const MemberRolesScreen({super.key, required this.choir});
  final ChoirModel choir;

  @override
  State<MemberRolesScreen> createState() => _MemberRolesScreenState();
}

class _MemberRolesScreenState extends State<MemberRolesScreen> {
  bool _isLoading = false;

  /// Starts as the choir's admin and follows changes made on this screen.
  late String _adminId = widget.choir.adminId;

  final List<Map<String, dynamic>> _roleDefinitions = [
    {
      'role': 'admin',
      'titleKey': 'rolesAdminTitle',
      'descriptionKey': 'rolesAdminDescription',
      'permissionKeys': [
        'rolesPermManageMembers',
        'rolesPermEditSettings',
        'rolesPermManagePayments',
        'viewReports',
      ],
      'color': Colors.deepPurple,
      'icon': Icons.verified_user,
    },
    {
      'role': 'leader',
      'titleKey': 'rolesLeaderTitle',
      'descriptionKey': 'rolesLeaderDescription',
      'permissionKeys': [
        'rolesPermManageMembers',
        'rolesPermEditSettings',
        'rolesPermDeleteChoir',
        'viewReports',
        'rolesPermManagePayments',
      ],
      'color': Colors.red,
      'icon': Icons.admin_panel_settings,
    },
    {
      'role': 'assistant',
      'titleKey': 'rolesAssistantTitle',
      'descriptionKey': 'rolesAssistantDescription',
      'permissionKeys': [
        'rolesPermManageMembers',
        'takeAttendance',
        'viewReports',
        'rolesPermSendMessages',
      ],
      'color': Colors.orange,
      'icon': Icons.supervisor_account,
    },
    {
      'role': 'secretary',
      'titleKey': 'rolesSecretaryTitle',
      'descriptionKey': 'rolesSecretaryDescription',
      'permissionKeys': [
        'rolesPermSendMessages',
        'takeAttendance',
        'viewReports',
      ],
      'color': Colors.blue,
      'icon': Icons.edit_note,
    },
    {
      'role': 'treasurer',
      'titleKey': 'rolesTreasurerTitle',
      'descriptionKey': 'rolesTreasurerDescription',
      'permissionKeys': [
        'rolesPermManagePayments',
        'rolesPermViewFinancialReports',
        'rolesPermExportData',
      ],
      'color': Colors.green,
      'icon': Icons.account_balance,
    },
    {
      'role': 'member',
      'titleKey': 'rolesMemberTitle',
      'descriptionKey': 'rolesMemberDescription',
      'permissionKeys': [
        'rolesPermViewMessages',
        'rolesPermViewOwnProfile',
        'rolesPermViewAttendance',
      ],
      'color': AppColors.gray500,
      'icon': Icons.person,
    },
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMembers();
    });
  }

  void _loadMembers() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final memberController = Provider.of<MemberController>(
        context,
        listen: false,
      );
      await memberController.loadChoirMembers(widget.choir.id);
    } catch (e) {
      Helpers.showErrorSnackbar('${context.tr('rolesLoadMembersFailed')}: $e');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('rolesMemberRolesTitle')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: Consumer3<MemberController, ChoirController, AuthController>(
          builder:
              (
                context,
                memberController,
                choirController,
                authController,
                child,
              ) {
                if (_isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildRoleDefinitions(),
                      const SizedBox(height: 24),
                      _buildMembersList(memberController, authController),
                    ],
                  ),
                );
              },
        ),
      ),
    );
  }

  Widget _buildRoleDefinitions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('rolesDefinitionsTitle'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.gray800,
          ),
        ),
        const SizedBox(height: 16),
        ..._roleDefinitions.map((role) => _buildRoleCard(role)),
      ],
    );
  }

  Widget _buildRoleCard(Map<String, dynamic> role) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: (role['color'] as Color).withAlpha(30),
                  child: Icon(
                    role['icon'] as IconData,
                    color: AppColors.readable(role['color'] as Color),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(role['titleKey'] as String),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        context.tr(role['descriptionKey'] as String),
                        style: TextStyle(
                          color: AppColors.gray600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${context.tr('rolesPermissionsLabel')}:',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: (role['permissionKeys'] as List<String>).map((
                permissionKey,
              ) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (role['color'] as Color).withAlpha(20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    context.tr(permissionKey),
                    style: TextStyle(
                      color: AppColors.readable(role['color'] as Color),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMembersList(
    MemberController memberController,
    AuthController authController,
  ) {
    final members = memberController.membersWithUserInfo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.tr('rolesAssignMemberRoles'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.gray800,
              ),
            ),
            const Spacer(),
            Text(
              '${members.length} ${context.tr('members')}',
              style: TextStyle(color: AppColors.gray600, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (members.isEmpty)
          _buildEmptyState()
        else
          ...members.map(
            (member) => _buildMemberRoleCard(member, authController),
          ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.people_outline, size: 48, color: AppColors.gray400),
            const SizedBox(height: 16),
            Text(
              context.tr('rolesNoMembersFound'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.gray500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('rolesAddMembersHint'),
              style: TextStyle(color: AppColors.gray600, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberRoleCard(
    Map<String, dynamic> member,
    AuthController authController,
  ) {
    final userData = member['users'] ?? {};
    final fullName = userData['full_name'] ?? context.tr('rolesUnknownMember');
    final email = userData['email'] ?? '';
    final memberUserId = member['user_id'] ?? '';
    final isChoirAdmin = memberUserId == _adminId;
    final currentRole = isChoirAdmin ? 'admin' : (member['role'] ?? 'member');

    // The leader and the choir admin keep their role from here; an admin can
    // still hand the choir admin role to someone else.
    final isLeader = memberUserId == widget.choir.leaderId;
    final me = authController.currentUser;
    final canManage =
        me != null &&
        (me.isAdmin ||
            me.id == widget.choir.leaderId ||
            me.id == _adminId ||
            context.read<MyChoirPermissions>().can(
              ChoirPermission.assignRoles,
              widget.choir.id,
            ));
    final canEdit = canManage && !isLeader && !isChoirAdmin;
    final canAssignAdmin = context.read<MyChoirPermissions>().can(
      ChoirPermission.assignRoles,
      widget.choir.id,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: _getRoleColor(currentRole).withAlpha(30),
              child: Text(
                fullName.isNotEmpty ? fullName[0].toUpperCase() : 'U',
                style: TextStyle(
                  color: _getRoleColor(currentRole),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fullName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (email.isNotEmpty)
                    Text(
                      email,
                      style: TextStyle(color: AppColors.gray600, fontSize: 14),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        _getRoleIcon(currentRole),
                        size: 16,
                        color: _getRoleColor(currentRole),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _getRoleTitle(context, currentRole),
                        style: TextStyle(
                          color: _getRoleColor(currentRole),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (isLeader) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red.withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            context.tr('rolesOwnerBadge'),
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (canEdit)
              PopupMenuButton<String>(
                onSelected: (role) => _changeRole(member, role),
                itemBuilder: (context) => _roleDefinitions
                    .where(
                      (role) =>
                          role['role'] != 'leader' &&
                          (role['role'] != 'admin' || canAssignAdmin),
                    ) // Can't assign leader; only an admin assigns the choir admin
                    .map(
                      (role) => PopupMenuItem<String>(
                        value: role['role'] as String,
                        child: Row(
                          children: [
                            Icon(
                              role['icon'] as IconData,
                              size: 20,
                              color: AppColors.readable(role['color'] as Color),
                            ),
                            const SizedBox(width: 12),
                            Text(context.tr(role['titleKey'] as String)),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                child: const Icon(Icons.more_vert),
              )
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }

  Color _getRoleColor(String role) {
    final roleData = _roleDefinitions.firstWhere(
      (r) => r['role'] == role,
      orElse: () => _roleDefinitions.last,
    );
    return roleData['color'] as Color;
  }

  IconData _getRoleIcon(String role) {
    final roleData = _roleDefinitions.firstWhere(
      (r) => r['role'] == role,
      orElse: () => _roleDefinitions.last,
    );
    return roleData['icon'] as IconData;
  }

  String _getRoleTitle(BuildContext context, String role) {
    final roleData = _roleDefinitions.firstWhere(
      (r) => r['role'] == role,
      orElse: () => _roleDefinitions.last,
    );
    return context.tr(roleData['titleKey'] as String);
  }

  void _changeRole(Map<String, dynamic> member, String newRole) async {
    final userData = member['users'] ?? {};
    final fullName = userData['full_name'] ?? context.tr('rolesUnknownMember');

    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text(context.tr('rolesChangeMemberRole')),
        content: Text(
          '${context.tr('rolesChangeRolePrompt')} $fullName\'s ${context.tr('rolesRoleToLabel')} ${_getRoleTitle(context, newRole)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Get.back(result: true),
            child: Text(context.tr('rolesChangeRole')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (!mounted) return;
      setState(() {
        _isLoading = true;
      });

      try {
        final memberController = Provider.of<MemberController>(
          context,
          listen: false,
        );

        final bool success;
        if (newRole == 'admin') {
          // The choir's admin is a column on the choir, not a member role.
          success = await Provider.of<ChoirController>(
            context,
            listen: false,
          ).setChoirAdmin(widget.choir.id, member['user_id'] ?? '');
          if (success) _adminId = member['user_id'] ?? '';
        } else {
          success = await memberController.updateMemberRole(
            memberId: member['id'],
            choirId: widget.choir.id,
            newRole: newRole,
          );
        }

        if (!mounted) return;
        if (success) {
          Helpers.showSuccessSnackbar(
            '$fullName\'s ${context.tr('rolesRoleUpdatedTo')} ${_getRoleTitle(context, newRole)}',
          );
          _loadMembers(); // Reload to show changes
        } else {
          Helpers.showErrorSnackbar(context.tr('rolesUpdateRoleFailed'));
        }
      } catch (e) {
        Helpers.showErrorSnackbar('${context.tr('rolesUpdateRoleError')}: $e');
      } finally {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
}
