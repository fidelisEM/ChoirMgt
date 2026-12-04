import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/member_controller.dart';
import '../../models/models.dart';
import '../../services/error_service.dart';
import '../../services/loading_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/logger.dart';
import '../../widgets/form_widgets.dart';
import '../../widgets/page_column.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../utils/choir_permissions.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';

class AddMemberScreen extends StatefulWidget {
  const AddMemberScreen({
    super.key,
    required this.choirId,
    required this.choirName,
  });
  final String choirId;
  final String choirName;

  @override
  State<AddMemberScreen> createState() => _AddMemberScreenState();
}

class _AddMemberScreenState extends State<AddMemberScreen> {
  final _formKey = GlobalKey<FormBuilderState>();
  final _searchController = TextEditingController();
  UserModel? _selectedUser;
  String _searchQuery = '';
  MemberRole _selectedRole = MemberRole.choir;
  MemberLevel _selectedLevel = MemberLevel.choir;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A choir with an acronym gets the ID from the database; only an older
      // choir without one still suggests a number here.
      if (!_idIsAutomatic) _generateRegistrationNumber();
      _searchUsers('');
    });
  }

  /// Whether this choir has an acronym, so the database issues member IDs.
  bool get _idIsAutomatic => context.read<ChoirController>().choirs.any(
    (c) => c.id == widget.choirId && c.code != null,
  );

  void _generateRegistrationNumber() async {
    final memberController = Provider.of<MemberController>(
      context,
      listen: false,
    );
    final regNumber = await memberController.generateRegistrationNumber(
      widget.choirId,
    );
    _formKey.currentState?.fields['registrationNumber']?.didChange(regNumber);
  }

  void _searchUsers(String query) {
    setState(() {
      _searchQuery = query;
    });

    final memberController = Provider.of<MemberController>(
      context,
      listen: false,
    );
    memberController.searchAvailableUsers(
      choirId: widget.choirId,
      query: query,
    );
  }

  /// Only an admin can make someone the choir admin.
  bool _canPickRole(MemberRole role) =>
      role != MemberRole.admin ||
      context.read<MyChoirPermissions>().can(
        ChoirPermission.assignRoles,
        widget.choirId,
      );

  void _selectUser(UserModel user) {
    setState(() {
      _selectedUser = user;
      _searchController.text = user.fullName;
    });
  }

  void _addMember() async {
    if (_selectedUser == null) {
      context.showErrorMessage(
        context.tr('memberSelectUserPrompt'),
        type: ErrorType.validation,
      );
      return;
    }

    if (!(_formKey.currentState?.saveAndValidate() ?? false)) {
      context.showErrorMessage(
        context.tr('memberCheckFormErrors'),
        type: ErrorType.validation,
      );
      return;
    }

    try {
      final formData = _formKey.currentState!.value;
      final memberController = Provider.of<MemberController>(
        context,
        listen: false,
      );

      // Prepare metadata based on role
      Map<String, dynamic>? metadata;
      if (_selectedRole == MemberRole.leader &&
          formData['leaderPosition'] != null) {
        metadata = {'position': formData['leaderPosition']};
      } else if (_selectedRole == MemberRole.committee &&
          formData['committeeName'] != null) {
        metadata = {'committee': formData['committeeName']};
      } else if (_selectedRole == MemberRole.trainer &&
          formData['trainerPosition'] != null) {
        metadata = {'position': formData['trainerPosition']};
      }

      await LoadingService.withLoading(
        context,
        () async {
          final success = await memberController.addMemberToChoir(
            userId: _selectedUser!.id,
            choirId: widget.choirId,
            customRegistrationNumber: formData['registrationNumber'],
            role: _selectedRole,
            level: _selectedLevel,
            metadata: metadata,
          );

          if (!success) {
            throw Exception(
              memberController.errorMessage ?? context.tr('memberAddFailed'),
            );
          }

          // The choir's admin is a column on the choir, not just a member role.
          if (_selectedRole == MemberRole.admin) {
            final adminSet = await context
                .read<ChoirController>()
                .setChoirAdmin(widget.choirId, _selectedUser!.id);
            if (!adminSet) {
              throw Exception(context.tr('memberAdminAssignFailed'));
            }
          }
        },
        loadingMessage:
            '${context.tr('memberAddingPrefix')} ${_selectedUser!.fullName} ${context.tr('memberAddingSuffix')}',
        successMessage:
            '${_selectedUser!.fullName} ${context.tr('memberAddedSuccessSuffix')}',
      );

      // Success - tell them the ID the new member was given, then go back.
      if (!mounted) return;
      final issued = await MemberService().registrationNumberOf(
        userId: _selectedUser!.id,
        choirId: widget.choirId,
      );
      if (issued != null && mounted) {
        Get.snackbar(
          context.tr('memberIdIs'),
          '${_selectedUser!.fullName}: $issued',
          backgroundColor: AppColors.success,
          colorText: Colors.white,
          duration: const Duration(seconds: 6),
        );
      }
      Get.back(result: true);
    } on AppError catch (e) {
      if (!mounted) return;
      context.showError(e);
    } catch (e) {
      if (!mounted) return;
      context.showErrorMessage(
        context.tr('memberAddFailedRetry'),
        type: ErrorType.unknown,
      );
      ErrorService().logError(
        ErrorService().createDatabaseError(
          'Add member failed',
          technicalMessage: e.toString(),
        ),
      );
    }
  }

  Widget _buildRoleSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('memberRoleLabel'),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.gray800,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.gray300),
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: MemberRole.values.where(_canPickRole).map((role) {
              final isSelected = _selectedRole == role;
              return FilterChip(
                selected: isSelected,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getRoleIcon(role),
                      size: 16,
                      color: isSelected ? Colors.white : _getRoleColor(role),
                    ),
                    const SizedBox(width: 8),
                    Text(_getRoleDisplayName(role)),
                  ],
                ),
                onSelected: (selected) {
                  setState(() {
                    _selectedRole = role;
                  });
                },
                selectedColor: _getRoleColor(role),
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _getRoleColor(_selectedRole).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _getRoleIcon(_selectedRole),
                color: _getRoleColor(_selectedRole),
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _getRoleDescription(_selectedRole),
                  style: TextStyle(
                    color: _getRoleColor(_selectedRole),
                    fontSize: 12,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getRoleDisplayName(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return context.tr('memberRoleAdmin');
      case MemberRole.leader:
        return context.tr('memberRoleLeader');
      case MemberRole.committee:
        return context.tr('memberRoleCommittee');
      case MemberRole.board:
        return context.tr('memberRoleBoard');
      case MemberRole.choir:
        return context.tr('memberRoleChoir');
      case MemberRole.patron:
        return context.tr('memberRolePatron');
      case MemberRole.trainer:
        return context.tr('memberRoleTrainer');
    }
  }

  IconData _getRoleIcon(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return Icons.verified_user;
      case MemberRole.leader:
        return Icons.admin_panel_settings;
      case MemberRole.committee:
        return Icons.business_center;
      case MemberRole.board:
        return Icons.corporate_fare;
      case MemberRole.choir:
        return Icons.music_note;
      case MemberRole.patron:
        return Icons.star;
      case MemberRole.trainer:
        return Icons.school;
    }
  }

  Color _getRoleColor(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return AppColors.readable(Colors.deepPurple);
      case MemberRole.leader:
        return AppColors.readable(Colors.red.shade600);
      case MemberRole.committee:
        return AppColors.readable(Colors.orange.shade600);
      case MemberRole.board:
        return AppColors.readable(Colors.purple.shade600);
      case MemberRole.choir:
        return AppColors.readable(Colors.blue.shade600);
      case MemberRole.patron:
        return AppColors.readable(Colors.amber.shade600);
      case MemberRole.trainer:
        return AppColors.readable(Colors.green.shade600);
    }
  }

  String _getRoleDescription(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return context.tr('memberRoleDescAdmin');
      case MemberRole.leader:
        return context.tr('memberRoleDescLeader');
      case MemberRole.committee:
        return context.tr('memberRoleDescCommittee');
      case MemberRole.board:
        return context.tr('memberRoleDescBoard');
      case MemberRole.choir:
        return context.tr('memberRoleDescChoir');
      case MemberRole.patron:
        return context.tr('memberRoleDescPatron');
      case MemberRole.trainer:
        return context.tr('memberRoleDescTrainer');
    }
  }

  Widget _buildLevelSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('memberLevelLabel'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.gray300),
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: MemberLevel.values.map((level) {
              final isSelected = _selectedLevel == level;
              return FilterChip(
                selected: isSelected,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getLevelIcon(level),
                      size: 16,
                      color: isSelected ? Colors.white : _getLevelColor(level),
                    ),
                    const SizedBox(width: 8),
                    Text(_getLevelDisplayName(level)),
                  ],
                ),
                onSelected: (selected) {
                  setState(() {
                    _selectedLevel = level;
                  });
                },
                selectedColor: _getLevelColor(level),
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _getLevelColor(_selectedLevel).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _getLevelIcon(_selectedLevel),
                color: _getLevelColor(_selectedLevel),
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _getLevelDescription(_selectedLevel),
                  style: TextStyle(
                    color: _getLevelColor(_selectedLevel),
                    fontSize: 12,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getLevelDisplayName(MemberLevel level) {
    switch (level) {
      case MemberLevel.national:
        return context.tr('memberLevelNational');
      case MemberLevel.diocese:
        return context.tr('memberLevelDiocese');
      case MemberLevel.decania:
        return context.tr('memberLevelDecania');
      case MemberLevel.parish:
        return context.tr('memberLevelParish');
      case MemberLevel.choir:
        return context.tr('memberLevelChoir');
    }
  }

  IconData _getLevelIcon(MemberLevel level) {
    switch (level) {
      case MemberLevel.national:
        return Icons.flag;
      case MemberLevel.diocese:
        return Icons.account_balance;
      case MemberLevel.decania:
        return Icons.holiday_village;
      case MemberLevel.parish:
        return Icons.church;
      case MemberLevel.choir:
        return Icons.music_note;
    }
  }

  Color _getLevelColor(MemberLevel level) {
    switch (level) {
      case MemberLevel.national:
        return Colors.red;
      case MemberLevel.diocese:
        return Colors.purple;
      case MemberLevel.decania:
        return Colors.teal;
      case MemberLevel.parish:
        return Colors.blue;
      case MemberLevel.choir:
        return Colors.green;
    }
  }

  String _getLevelDescription(MemberLevel level) {
    switch (level) {
      case MemberLevel.national:
        return context.tr('memberLevelDescNational');
      case MemberLevel.diocese:
        return context.tr('memberLevelDescDiocese');
      case MemberLevel.decania:
        return context.tr('memberLevelDescDecania');
      case MemberLevel.parish:
        return context.tr('memberLevelDescParish');
      case MemberLevel.choir:
        return context.tr('memberLevelDescChoir');
    }
  }

  @override
  Widget build(BuildContext context) {
    Logger.debug(
      'AddMemberScreen build - choirId: ${widget.choirId}, choirName: ${widget.choirName}',
    );
    Logger.debug(
      'Search query: "$_searchQuery", Selected user: $_selectedUser',
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${context.tr('memberAddToChoirTitle')} ${widget.choirName}',
        ),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Get.back(),
        ),
        actions: [
          // Debug info
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              Get.snackbar(
                'Debug Info',
                'Choir: ${widget.choirId}\nSearch: "$_searchQuery"\nSelected: ${_selectedUser?.fullName ?? "None"}',
                backgroundColor: Colors.blue,
                colorText: Colors.white,
              );
            },
          ),
        ],
      ),
      body: PageColumn(
        child: SafeArea(
          child: Column(
            children: [
              // Search section
              Container(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('memberSearchUserLabel'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: context.tr('memberSearchByNameEmailHint'),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  _searchUsers('');
                                  setState(() {
                                    _selectedUser = null;
                                  });
                                },
                              )
                            : null,
                      ),
                      onChanged: _searchUsers,
                    ),
                  ],
                ),
              ),

              // Search results
              if (_selectedUser == null)
                Expanded(
                  flex: 2,
                  child: Consumer<MemberController>(
                    builder: (context, memberController, child) {
                      if (memberController.isLoading) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final users = memberController.availableUsers;

                      if (users.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.search_off,
                                size: 64,
                                color: AppColors.gray500,
                              ),
                              const SizedBox(height: 16),
                              Text(context.tr('memberNoUsersFound')),
                              Text(context.tr('memberTryDifferentSearch')),
                            ],
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: users.length,
                        itemBuilder: (context, index) {
                          final user = users[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Theme.of(context).primaryColor,
                                child: Text(
                                  user.fullName.isNotEmpty
                                      ? user.fullName[0].toUpperCase()
                                      : 'U',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              title: Text(
                                user.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(user.email),
                                  if (user.phoneNumber.isNotEmpty)
                                    Text(
                                      user.phoneNumber,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.gray600,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: ElevatedButton(
                                onPressed: () => _selectUser(user),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Theme.of(
                                    context,
                                  ).primaryColor,
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(context.tr('select')),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),

              // Selected user info and form
              if (_selectedUser != null)
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Selected user card
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  child: Text(
                                    _selectedUser!.fullName.isNotEmpty
                                        ? _selectedUser!.fullName[0]
                                              .toUpperCase()
                                        : 'U',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedUser!.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Text(
                                        _selectedUser!.email,
                                        style: TextStyle(
                                          color: AppColors.gray600,
                                        ),
                                      ),
                                      if (_selectedUser!.phoneNumber.isNotEmpty)
                                        Text(
                                          _selectedUser!.phoneNumber,
                                          style: TextStyle(
                                            color: AppColors.gray600,
                                          ),
                                        ),
                                      if (_selectedUser!
                                          .suggestedChoir
                                          .isNotEmpty)
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.music_note,
                                              size: 14,
                                              color: AppColors.gray600,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              '${context.tr('memberSuggestedChoirLabel')}: ${_selectedUser!.suggestedChoir}',
                                              style: TextStyle(
                                                color: AppColors.gray600,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    setState(() {
                                      _selectedUser = null;
                                      _searchController.clear();
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Member details form
                        Text(
                          context.tr('memberDetailsLabel'),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),

                        const SizedBox(height: 16),

                        FormBuilder(
                          key: _formKey,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  if (_idIsAutomatic)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.08,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.badge_outlined,
                                            color: AppColors.primary,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              context.tr('memberIdAuto'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    FormBuilderField<String>(
                                      name: 'registrationNumber',
                                      builder: (FormFieldState<String?> field) {
                                        return RegistrationNumberFormField(
                                          label: context.tr(
                                            'memberRegistrationNumberLabel',
                                          ),
                                          initialValue: field.value,
                                          onChanged: (value) =>
                                              field.didChange(value),
                                          required: true,
                                        );
                                      },
                                    ),

                                  const SizedBox(height: 20),

                                  _buildRoleSelection(),

                                  const SizedBox(height: 20),

                                  _buildLevelSelection(),

                                  const SizedBox(height: 20),

                                  // Additional fields based on role
                                  if (_selectedRole == MemberRole.leader)
                                    Column(
                                      children: [
                                        FormBuilderDropdown<String>(
                                          name: 'leaderPosition',
                                          decoration: InputDecoration(
                                            labelText: context.tr(
                                              'memberLeadershipPositionLabel',
                                            ),
                                            prefixIcon: const Icon(
                                              Icons.admin_panel_settings,
                                            ),
                                            border: const OutlineInputBorder(),
                                          ),
                                          validator:
                                              FormBuilderValidators.compose([
                                                FormBuilderValidators.required(),
                                              ]),
                                          items:
                                              const [
                                                    'Chairperson',
                                                    'Vice-Chairperson',
                                                    'Assistant Chairperson',
                                                    'Secretary',
                                                    'Vice-Secretary',
                                                    'Assistant Secretary',
                                                    'Treasurer',
                                                    'Assistant Treasurer',
                                                    'Organizing Secretary',
                                                    'Music Director',
                                                    'Assistant Music Director',
                                                    'Director',
                                                    'Assistant Director',
                                                    'President',
                                                    'Vice-President',
                                                    'Assistant President',
                                                    'Other',
                                                  ]
                                                  .map(
                                                    (position) =>
                                                        DropdownMenuItem(
                                                          value: position,
                                                          child: Text(position),
                                                        ),
                                                  )
                                                  .toList(),
                                        ),
                                        const SizedBox(height: 20),
                                      ],
                                    ),

                                  if (_selectedRole == MemberRole.committee)
                                    Column(
                                      children: [
                                        FormBuilderDropdown<String>(
                                          name: 'committeeName',
                                          decoration: InputDecoration(
                                            labelText: context.tr(
                                              'memberCommitteeNameLabel',
                                            ),
                                            prefixIcon: const Icon(
                                              Icons.business_center,
                                            ),
                                            border: const OutlineInputBorder(),
                                          ),
                                          validator:
                                              FormBuilderValidators.compose([
                                                FormBuilderValidators.required(),
                                              ]),
                                          items:
                                              const [
                                                    'Finance Committee',
                                                    'Events Committee',
                                                    'Music Committee',
                                                    'Disciplinary Committee',
                                                    'Fundraising Committee',
                                                    'Welfare Committee',
                                                    'Youth Committee',
                                                    'Women Committee',
                                                    'Men Committee',
                                                    'Publicity Committee',
                                                    'Training Committee',
                                                    'Other',
                                                  ]
                                                  .map(
                                                    (committee) =>
                                                        DropdownMenuItem(
                                                          value: committee,
                                                          child: Text(
                                                            committee,
                                                          ),
                                                        ),
                                                  )
                                                  .toList(),
                                        ),
                                        const SizedBox(height: 20),
                                      ],
                                    ),

                                  if (_selectedRole == MemberRole.trainer)
                                    Column(
                                      children: [
                                        FormBuilderDropdown<String>(
                                          name: 'trainerPosition',
                                          decoration: InputDecoration(
                                            labelText: context.tr(
                                              'memberTrainerPositionLabel',
                                            ),
                                            prefixIcon: const Icon(
                                              Icons.school,
                                            ),
                                            border: const OutlineInputBorder(),
                                          ),
                                          validator:
                                              FormBuilderValidators.compose([
                                                FormBuilderValidators.required(),
                                              ]),
                                          items:
                                              const [
                                                    'Head Trainer',
                                                    'Assistant Trainer',
                                                    'Music Trainer',
                                                    'Voice Coach',
                                                    'Choir Master',
                                                    'Assistant Choir Master',
                                                    'Accompanist',
                                                    'Music Theory Instructor',
                                                    'Performance Coach',
                                                    'Other',
                                                  ]
                                                  .map(
                                                    (position) =>
                                                        DropdownMenuItem(
                                                          value: position,
                                                          child: Text(position),
                                                        ),
                                                  )
                                                  .toList(),
                                        ),
                                        const SizedBox(height: 20),
                                      ],
                                    ),

                                  Consumer<MemberController>(
                                    builder:
                                        (context, memberController, child) {
                                          return SizedBox(
                                            width: double.infinity,
                                            child: LoadingButton(
                                              onPressed: _addMember,
                                              text: context.tr(
                                                'memberAddToChoirButton',
                                              ),
                                              isLoading:
                                                  memberController.isLoading,
                                              color: Theme.of(
                                                context,
                                              ).primaryColor,
                                              textColor: Colors.white,
                                            ),
                                          );
                                        },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
