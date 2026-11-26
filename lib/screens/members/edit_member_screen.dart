import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/member_controller.dart';
import '../../models/choir_member_model.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/logger.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_widgets.dart';
import '../../widgets/page_column.dart';
import '../../controllers/choir_controller.dart';
import '../../utils/member_role_labels.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/voice_part.dart';
import '../../utils/admin_guard.dart';
import '../../services/member_service.dart';

class EditMemberScreen extends StatefulWidget {
  const EditMemberScreen({super.key, required this.member});
  final Map<String, dynamic> member;

  @override
  State<EditMemberScreen> createState() => _EditMemberScreenState();
}

class _EditMemberScreenState extends State<EditMemberScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _registrationNumberController = TextEditingController();

  MemberStatus _selectedStatus = MemberStatus.active;
  MemberRole _selectedRole = MemberRole.choir;
  final List<MemberRole> _extraRoles = [];
  bool _hadExtraRoles = false;
  String? _voicePart;
  bool _hadVoicePart = false;
  MemberLevel _selectedLevel = MemberLevel.choir;
  bool _isLoading = false;
  String? _selectedPosition;
  String? _selectedCommittee;

  final List<MemberStatus> _statusOptions = [
    MemberStatus.active,
    MemberStatus.inactive,
    MemberStatus.suspended,
  ];
  final List<MemberRole> _roleOptions = MemberRole.values;

  @override
  void initState() {
    super.initState();
    _initializeFields();
  }

  void _initializeFields() {
    final userData = widget.member['users'];
    _fullNameController.text = userData?['full_name'] ?? '';
    _emailController.text = userData?['email'] ?? '';
    _phoneController.text = userData?['phone_number'] ?? '';
    _registrationNumberController.text =
        widget.member['registration_number'] ?? '';

    final statusString = widget.member['status'] ?? 'active';
    _selectedStatus = MemberStatus.values.firstWhere(
      (status) => status.name == statusString,
      orElse: () => MemberStatus.active,
    );

    final roleString = widget.member['role'] ?? 'choir';
    _selectedRole = MemberRole.values.firstWhere(
      (role) => role.name == roleString,
      orElse: () => MemberRole.choir,
    );

    final levelString = widget.member['level'] ?? 'choir';
    _selectedLevel = MemberLevel.values.firstWhere(
      (level) => level.name == levelString,
      orElse: () => MemberLevel.choir,
    );

    _extraRoles.addAll(extraRolesFromMetadata(widget.member['metadata']));
    _hadExtraRoles = _extraRoles.isNotEmpty;
    _voicePart = voicePartFromMetadata(widget.member['metadata']);
    _hadVoicePart = _voicePart != null;

    // Initialize position/committee from metadata
    final metadata = widget.member['metadata'] as Map<String, dynamic>?;
    if (metadata != null) {
      _selectedPosition = metadata['position'];
      _selectedCommittee = metadata['committee'];
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _registrationNumberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!context.can(ChoirPermission.manageMembers)) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.tr('memberEditTitle')),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.tr('memberOnlyLeadersCanEdit')),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('memberEditTitle')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 24),
                    _buildPersonalInfoSection(),
                    const SizedBox(height: 16),
                    _buildMembershipInfoSection(),
                    const SizedBox(height: 32),
                    _buildActionButtons(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return GlassCard(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.edit, size: 48, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('memberEditProfileHeader'),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('memberEditProfileSubtitle'),
            style: const TextStyle(color: AppColors.gray600, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalInfoSection() {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('memberPersonalInfoSection'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _fullNameController,
            decoration: InputDecoration(
              labelText: context.tr('fullName'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.person),
            ),
            validator: (value) => Validators.name(value),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _emailController,
            decoration: InputDecoration(
              labelText: context.tr('emailAddress'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.email),
            ),
            keyboardType: TextInputType.emailAddress,
            validator: (value) => Validators.email(value),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _phoneController,
            decoration: InputDecoration(
              labelText: context.tr('phoneNumber'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.phone),
            ),
            keyboardType: TextInputType.phone,
            validator: (value) => Validators.phoneNumber(value),
          ),
        ],
      ),
    );
  }

  Widget _buildMembershipInfoSection() {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('memberMembershipInfoSection'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _registrationNumberController,
            decoration: InputDecoration(
              labelText: context.tr('memberRegistrationNumberLabel'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.badge),
            ),
            validator: (value) => Validators.required(
              value,
              context.tr('memberRegistrationNumberFieldName'),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<MemberStatus>(
            initialValue: _selectedStatus,
            decoration: InputDecoration(
              labelText: context.tr('memberStatusLabel'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.info),
            ),
            items: _statusOptions.map((status) {
              return DropdownMenuItem<MemberStatus>(
                value: status,
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _getStatusColor(status.name),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(status.name.toUpperCase()),
                  ],
                ),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                _selectedStatus = value!;
              });
            },
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<MemberRole>(
            initialValue: _selectedRole,
            decoration: InputDecoration(
              labelText: context.tr('memberRoleLabel'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.admin_panel_settings),
            ),
            items: _roleOptions
                .where((role) {
                  // Only an admin can hand out the choir admin role; keep it in
                  // the list for someone who already has it.
                  return role != MemberRole.admin ||
                      _selectedRole == MemberRole.admin ||
                      (context.read<AuthController>().currentUser?.isAdmin ??
                          false);
                })
                .map((role) {
                  return DropdownMenuItem<MemberRole>(
                    value: role,
                    child: Row(
                      children: [
                        Icon(
                          _getRoleIcon(role),
                          size: 16,
                          color: _getRoleColor(role),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_getRoleLabel(role)} - ${_getRoleDescription(role)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  );
                })
                .toList(),
            onChanged: !_canAssignRoles
                ? null
                : (value) {
                    setState(() {
                      _selectedRole = value!;
                      // Clear position/committee when the role changes, unless
                      // an extra role still needs them.
                      if (!_extraRoles.contains(MemberRole.leader) &&
                          !_extraRoles.contains(MemberRole.trainer)) {
                        _selectedPosition = null;
                      }
                      if (!_extraRoles.contains(MemberRole.committee)) {
                        _selectedCommittee = null;
                      }
                    });
                  },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final role in _extraRoles)
                InputChip(
                  avatar: Icon(_getRoleIcon(role), size: 16),
                  label: Text(memberRoleLabel(context, role)),
                  onDeleted: () => setState(() => _extraRoles.remove(role)),
                ),
              OutlinedButton.icon(
                onPressed: _canAssignRoles ? _addRole : null,
                icon: const Icon(Icons.add, size: 18),
                label: Text(context.tr('memberAddRole')),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            context.tr('memberExtraRolesHint'),
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            initialValue: _voicePart,
            decoration: InputDecoration(
              labelText: context.tr('reqVoicePart'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.record_voice_over),
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(context.tr('reqVoicePartNotSet')),
              ),
              for (final part in voiceParts)
                DropdownMenuItem<String?>(
                  value: part,
                  child: Text(voicePartLabel(context, part)),
                ),
            ],
            onChanged: (value) => setState(() => _voicePart = value),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<MemberLevel>(
            initialValue: _selectedLevel,
            decoration: InputDecoration(
              labelText: context.tr('memberLevelLabel'),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.layers),
            ),
            items: MemberLevel.values.map((level) {
              return DropdownMenuItem<MemberLevel>(
                value: level,
                child: Row(
                  children: [
                    Icon(
                      _getLevelIcon(level),
                      size: 16,
                      color: _getLevelColor(level),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_getLevelLabel(level)} - ${_getLevelDescription(level)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                _selectedLevel = value!;
              });
            },
          ),
          const SizedBox(height: 16),

          // Additional fields based on role
          if (_holds(MemberRole.leader))
            Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedPosition,
                  decoration: InputDecoration(
                    labelText: context.tr('memberLeadershipPositionLabel'),
                    prefixIcon: const Icon(Icons.admin_panel_settings),
                    border: const OutlineInputBorder(),
                  ),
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
                            (position) => DropdownMenuItem(
                              value: position,
                              child: Text(position),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedPosition = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),

          if (_holds(MemberRole.committee))
            Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedCommittee,
                  decoration: InputDecoration(
                    labelText: context.tr('memberCommitteeNameLabel'),
                    prefixIcon: const Icon(Icons.business_center),
                    border: const OutlineInputBorder(),
                  ),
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
                            (committee) => DropdownMenuItem(
                              value: committee,
                              child: Text(committee),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedCommittee = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),

          // A leader's position and a trainer's share one entry; a leader wins.
          if (_holds(MemberRole.trainer) && !_holds(MemberRole.leader))
            Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedPosition,
                  decoration: InputDecoration(
                    labelText: context.tr('memberTrainerPositionLabel'),
                    prefixIcon: const Icon(Icons.school),
                    border: const OutlineInputBorder(),
                  ),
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
                            (position) => DropdownMenuItem(
                              value: position,
                              child: Text(position),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedPosition = value;
                    });
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withAlpha(30),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr('memberRoleStatusChangeNotice'),
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _isLoading ? null : () => Get.back(),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              context.tr('cancel'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton(
            onPressed: _isLoading ? null : _updateMember,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(
                    context.tr('memberSaveChangesButton'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return Colors.green;
      case 'inactive':
        return Colors.orange;
      case 'suspended':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  /// Only an admin (global or the choir's own) may assign roles and positions.
  /// Whether the member holds [role], as the main role or an extra one.
  bool _holds(MemberRole role) =>
      _selectedRole == role || _extraRoles.contains(role);

  bool get _canAssignRoles => context.read<MyChoirPermissions>().can(
    ChoirPermission.assignRoles,
    widget.member['choir_id'],
  );

  /// Roles this member could still be given on top of their main one.
  List<MemberRole> _rolesToAdd() {
    final isAdmin = _canAssignRoles;
    return MemberRole.values
        .where(
          (role) =>
              role != _selectedRole &&
              role != MemberRole.choir &&
              !_extraRoles.contains(role) &&
              (role != MemberRole.admin || isAdmin),
        )
        .toList();
  }

  Future<void> _addRole() async {
    final options = _rolesToAdd();
    if (options.isEmpty) {
      Helpers.showErrorSnackbar(context.tr('memberNoMoreRoles'));
      return;
    }
    final picked = await showDialog<MemberRole>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.tr('memberAddRoleTitle')),
        children: [
          for (final role in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, role),
              child: Row(
                children: [
                  Icon(
                    _getRoleIcon(role),
                    size: 18,
                    color: _getRoleColor(role),
                  ),
                  const SizedBox(width: 12),
                  Text(memberRoleLabel(context, role)),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _extraRoles.add(picked));
  }

  String _getRoleLabel(MemberRole role) {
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
        return context.tr('memberRoleChoirMemberLabel');
      case MemberRole.patron:
        return context.tr('memberRolePatron');
      case MemberRole.trainer:
        return context.tr('memberRoleTrainer');
    }
  }

  String _getRoleDescription(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return context.tr('memberRoleDescAdminShort');
      case MemberRole.leader:
        return context.tr('memberRoleDescLeaderShort');
      case MemberRole.committee:
        return context.tr('memberRoleDescCommitteeShort');
      case MemberRole.board:
        return context.tr('memberRoleDescBoardShort');
      case MemberRole.choir:
        return context.tr('memberRoleDescChoirShort');
      case MemberRole.patron:
        return context.tr('memberRoleDescPatronShort');
      case MemberRole.trainer:
        return context.tr('memberRoleDescTrainerShort');
    }
  }

  IconData _getRoleIcon(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return Icons.verified_user;
      case MemberRole.leader:
        return Icons.star;
      case MemberRole.committee:
        return Icons.group;
      case MemberRole.board:
        return Icons.business;
      case MemberRole.choir:
        return Icons.music_note;
      case MemberRole.patron:
        return Icons.favorite;
      case MemberRole.trainer:
        return Icons.school;
    }
  }

  Color _getRoleColor(MemberRole role) {
    switch (role) {
      case MemberRole.admin:
        return Colors.deepPurple;
      case MemberRole.leader:
        return Colors.amber;
      case MemberRole.committee:
        return Colors.blue;
      case MemberRole.board:
        return Colors.purple;
      case MemberRole.choir:
        return Colors.green;
      case MemberRole.patron:
        return Colors.red;
      case MemberRole.trainer:
        return Colors.orange;
    }
  }

  String _getLevelLabel(MemberLevel level) {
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

  String _getLevelDescription(MemberLevel level) {
    switch (level) {
      case MemberLevel.national:
        return context.tr('memberLevelDescNationalShort');
      case MemberLevel.diocese:
        return context.tr('memberLevelDescDioceseShort');
      case MemberLevel.decania:
        return context.tr('memberLevelDescDecania');
      case MemberLevel.parish:
        return context.tr('memberLevelDescParishShort');
      case MemberLevel.choir:
        return context.tr('memberLevelDescChoirShort');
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

  Future<void> _updateMember() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final memberController = Provider.of<MemberController>(
        context,
        listen: false,
      );
      final authController = Provider.of<AuthController>(
        context,
        listen: false,
      );

      if (!context.can(ChoirPermission.manageMembers)) {
        Helpers.showErrorSnackbar(context.tr('memberOnlyLeadersCanEdit'));
        return;
      }

      // A choir keeps at least one active Admin: refuse here with a clear
      // message (the database refuses too).
      final extraNow = {
        if (_selectedRole == MemberRole.admin) 'admin',
        ..._extraRoles.map((r) => r.name),
      };
      final original = widget.member;
      if (losesAdminSeat(
        roleBefore: '${original['role'] ?? 'choir'}',
        metadataBefore: original['metadata'],
        statusBefore: '${original['status'] ?? 'active'}',
        roleAfter: _selectedRole.name,
        metadataAfter: {'extra_roles': extraNow.toList()},
        statusAfter: _selectedStatus.name,
      )) {
        final others = await MemberService().otherActiveAdmins(
          '${original['choir_id']}',
          '${original['id']}',
        );
        if (others == 0) {
          Helpers.showErrorSnackbar(context.tr('memberLastAdminError'));
          return;
        }
      }

      Logger.debug('Updating member profile');
      Logger.debug(
        'Original user name: ${widget.member['users']?['full_name']}',
      );
      Logger.debug('New name from controller: ${_fullNameController.text}');

      // First update the user profile information (name, email, phone)
      bool userProfileSuccess = true;
      final userData = widget.member['users'];
      if (userData != null) {
        // Check if user profile data has changed
        final hasUserChanges =
            _fullNameController.text.trim() != (userData['full_name'] ?? '') ||
            _emailController.text.trim() != (userData['email'] ?? '') ||
            _phoneController.text.trim() != (userData['phone_number'] ?? '');

        if (hasUserChanges) {
          Logger.debug(
            'User profile changes detected, updating user profile...',
          );
          final userId = userData['id'];
          if (userId != null) {
            userProfileSuccess = await authController.updateUserProfileByUserId(
              userId: userId,
              displayName: _fullNameController.text.trim(),
              email: _emailController.text.trim(),
              phoneNumber: _phoneController.text.trim(),
            );
            Logger.debug('User profile update result: $userProfileSuccess');
          } else {
            Logger.warning('No user ID found, cannot update user profile');
            userProfileSuccess = false;
          }
        }
      }

      final success = await memberController.updateMemberStatus(
        memberId: widget.member['id'],
        choirId: widget.member['choir_id'],
        status: _selectedStatus,
      );

      // Prepare metadata based on role
      final roleDetails = roleDetailsMetadata(
        mainRole: _selectedRole,
        extraRoles: _extraRoles,
        position: _selectedPosition,
        committee: _selectedCommittee,
      );

      // Extra roles live next to the position/committee in the metadata.
      Map<String, dynamic>? metadata;
      final merged = <String, dynamic>{...roleDetails};
      if (_extraRoles.isNotEmpty) {
        merged['extra_roles'] = [for (final role in _extraRoles) role.name];
      }
      if (_voicePart != null) merged['voice_part'] = _voicePart;
      metadata = (merged.isEmpty && !_hadExtraRoles && !_hadVoicePart)
          ? null
          : merged;

      final detailsSuccess = await memberController.updateMemberDetails(
        memberId: widget.member['id'],
        choirId: widget.member['choir_id'],
        registrationNumber: _registrationNumberController.text.trim(),
        metadata: metadata,
      );

      final roleSuccess = await memberController.updateMemberRole(
        memberId: widget.member['id'],
        choirId: widget.member['choir_id'],
        newRole: _selectedRole.name,
      );

      var adminSuccess = true;
      if (_selectedRole == MemberRole.admin &&
          widget.member['user_id'] != null) {
        adminSuccess = await context.read<ChoirController>().setChoirAdmin(
          widget.member['choir_id'],
          widget.member['user_id'],
        );
      }

      final levelSuccess = await memberController.updateMemberLevel(
        memberId: widget.member['id'],
        choirId: widget.member['choir_id'],
        newLevel: _selectedLevel.name,
      );

      // Say which parts were not saved, so nobody has to guess what is
      // still old.
      final failed = [
        if (!userProfileSuccess) context.tr('memberPartProfile'),
        if (!success) context.tr('memberPartStatus'),
        if (!detailsSuccess) context.tr('memberPartDetails'),
        if (!roleSuccess || !adminSuccess) context.tr('memberPartRole'),
        if (!levelSuccess) context.tr('memberPartLevel'),
      ];
      if (failed.isEmpty) {
        Helpers.showSuccessSnackbar(context.tr('memberProfileUpdateSuccess'));
        Get.back(result: true); // Return success indicator
      } else {
        Helpers.showErrorSnackbar(
          '${context.tr('memberPartsNotSaved')} ${failed.join(', ')}',
        );
      }
    } catch (e) {
      Logger.error('Could not update member: $e');
      Helpers.showErrorSnackbar(context.tr('memberProfileUpdateFailed'));
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }
}
