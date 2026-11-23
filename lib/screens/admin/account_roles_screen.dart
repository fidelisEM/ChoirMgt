import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/account_roles.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// For Super Admins: who holds which account role. Admins can register
/// choirs and see every choir; Super Admins can also change these roles.
class AccountRolesScreen extends StatefulWidget {
  const AccountRolesScreen({super.key});

  @override
  State<AccountRolesScreen> createState() => _AccountRolesScreenState();
}

class _AccountRolesScreenState extends State<AccountRolesScreen> {
  final _service = UserService();
  List<UserModel> _users = [];
  String _query = '';
  UserRole? _filter;
  bool _loading = true;
  String? _savingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final users = await _service.getAllUsers();
    if (!mounted) return;
    setState(() {
      _users = users;
      _loading = false;
    });
  }

  Color _roleColor(UserRole r) {
    switch (r) {
      case UserRole.superAdmin:
        return AppColors.error;
      case UserRole.admin:
        return AppColors.warning;
      case UserRole.choirLeader:
        return AppColors.primary;
      case UserRole.choirMember:
        return AppColors.gray500;
    }
  }

  Future<void> _change(UserModel person) async {
    final picked = await showDialog<UserRole>(
      context: context,
      builder: (dialogContext) {
        var selected = person.role;
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: Text(person.fullName),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final role in accountRoles)
                      RadioListTile<UserRole>(
                        value: role,
                        groupValue: selected,
                        onChanged: (v) => setState(() => selected = v ?? role),
                        title: Text(context.tr(accountRoleLabelKey(role))),
                        subtitle: Text(
                          context.tr(accountRoleDescriptionKey(role)),
                          style: const TextStyle(fontSize: 12),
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
              FilledButton(
                onPressed: selected == person.role
                    ? null
                    : () => Navigator.pop(dialogContext, selected),
                child: Text(context.tr('evSave')),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;

    // Roles that open up every choir ask once more.
    if (roleNeedsWarning(picked)) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.tr('arConfirmTitle')),
          content: Text(
            '${person.fullName} → ${context.tr(accountRoleLabelKey(picked))}\n\n'
            '${context.tr(accountRoleDescriptionKey(picked))}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('arConfirmAction')),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }

    setState(() => _savingId = person.id);
    final failure = await _service.updateUserRole(person.id, picked);
    if (!mounted) return;
    setState(() => _savingId = null);
    if (failure == null) {
      Helpers.showSuccessSnackbar(
        '${person.fullName}: ${context.tr(accountRoleLabelKey(picked))}',
      );
      await _load();
    } else {
      Helpers.showErrorSnackbar(context.tr(failure));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthController>().currentUser;
    final counts = countByRole(_users);
    final shown = filterAccountUsers(_users, query: _query, role: _filter);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('arTitle'))),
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
                        icon: Icons.manage_accounts_rounded,
                        title: context.tr('arTitle'),
                        subtitle: context.tr('arSubtitle'),
                        stats: [
                          HeroStat(
                            '${(counts[UserRole.superAdmin] ?? 0) + (counts[UserRole.admin] ?? 0)}',
                            context.tr('arAdmins'),
                          ),
                          HeroStat(
                            '${counts[UserRole.choirLeader] ?? 0}',
                            context.tr('arLeaders'),
                          ),
                          HeroStat(
                            '${counts[UserRole.choirMember] ?? 0}',
                            context.tr('arMembers'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: context.tr('arSearch'),
                          prefixIcon: const Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          ChoiceChip(
                            label: Text(context.tr('attFilterAll')),
                            selected: _filter == null,
                            onSelected: (_) => setState(() => _filter = null),
                          ),
                          for (final role in accountRoles)
                            ChoiceChip(
                              label: Text(
                                '${context.tr(accountRoleLabelKey(role))} (${counts[role] ?? 0})',
                              ),
                              selected: _filter == role,
                              onSelected: (_) => setState(() => _filter = role),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (shown.isEmpty)
                        EmptyState(
                          icon: Icons.person_search_outlined,
                          text: context.tr('arNone'),
                        ),
                      for (final person in shown)
                        SoftCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: _roleColor(
                                  person.role,
                                ).withValues(alpha: 0.15),
                                child: Text(
                                  person.fullName.isNotEmpty
                                      ? person.fullName[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    color: _roleColor(person.role),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      person.fullName.isEmpty
                                          ? person.email
                                          : person.fullName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.gray800,
                                      ),
                                    ),
                                    Text(
                                      person.email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.gray500,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusPill(
                                context.tr(accountRoleLabelKey(person.role)),
                                _roleColor(person.role),
                              ),
                              const SizedBox(width: 4),
                              if (person.id == me?.id)
                                Text(
                                  context.tr('arYou'),
                                  style: const TextStyle(
                                    color: AppColors.gray500,
                                    fontSize: 12,
                                  ),
                                )
                              else if (_savingId == person.id)
                                const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                IconButton(
                                  tooltip: context.tr('arChange'),
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _change(person),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
