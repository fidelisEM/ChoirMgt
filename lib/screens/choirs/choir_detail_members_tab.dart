// ignore_for_file: invalid_use_of_protected_member
part of 'choir_detail_screen.dart';

/// The members tab: the list, its filters and what can be done with a member.
extension _ChoirDetailMembers on _ChoirDetailScreenState {
  Widget _buildMembersTab() {
    return Consumer<ChoirController>(
      builder: (context, choirController, child) {
        if (choirController.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final allMembers = choirController.choirMembers;

        // Filter members based on search and status
        final filteredMembers = _filterMembers(allMembers);

        return Column(
          children: [
            _buildMembersHeader(allMembers),
            if (allMembers.isNotEmpty) _buildMembersFilters(),
            Expanded(
              child: allMembers.isEmpty
                  ? _buildEmptyMembersState()
                  : filteredMembers.isEmpty
                  ? _buildNoResultsState()
                  : _buildMembersList(filteredMembers),
            ),
          ],
        );
      },
    );
  }

  String _getMemberDisplayName(ChoirMemberModel member) {
    final user = _userCache[member.userId];
    if (user != null) {
      return user.fullName;
    }

    // Fallback to registration number if user data is not available
    return '${context.tr('choirMemberFallbackPrefix')} ${member.registrationNumber}';
  }

  // Enhanced Members Tab Helper Methods
  Widget _buildMembersHeader(List<ChoirMemberModel> allMembers) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${allMembers.length} ${context.tr('members')}',
                  style: mlText(size: 18, weight: FontWeight.w700),
                ),
                if (allMembers.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _getMembersStatusSummary(allMembers),
                    style: mlText(
                      size: 13,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (allMembers.length > 3) // Show search if more than 3 members
            IconButton(
              onPressed: () {
                setState(() {
                  _isSearchActive = !_isSearchActive;
                  if (!_isSearchActive) {
                    _searchController.clear();
                  }
                });
              },
              icon: Icon(
                _isSearchActive ? Icons.search_off : Icons.search,
                color: MusicLibraryColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }

  String _getMembersStatusSummary(List<ChoirMemberModel> members) {
    final active = members.where((m) => m.status == MemberStatus.active).length;
    final inactive = members
        .where((m) => m.status == MemberStatus.inactive)
        .length;
    final suspended = members
        .where((m) => m.status == MemberStatus.suspended)
        .length;

    final List<String> parts = [];
    if (active > 0) parts.add('$active ${context.tr('active').toLowerCase()}');
    if (inactive > 0) {
      parts.add('$inactive ${context.tr('inactive').toLowerCase()}');
    }
    if (suspended > 0) {
      parts.add(
        '$suspended ${context.tr('choirSuspendedLabel').toLowerCase()}',
      );
    }

    return parts.join(' • ');
  }

  Widget _buildMembersFilters() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          if (_isSearchActive)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: MusicLibraryColors.card,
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
                          hintText: context.tr('choirSearchMembersHint'),
                          hintStyle: mlText(
                            size: 14,
                            color: MusicLibraryColors.textSecondary,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onChanged: (value) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip(
                  label: context.tr('choirAllStatusLabel'),
                  isSelected: _selectedStatusFilter == 'all',
                  onSelected: () =>
                      setState(() => _selectedStatusFilter = 'all'),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  label: context.tr('active'),
                  isSelected: _selectedStatusFilter == 'active',
                  onSelected: () =>
                      setState(() => _selectedStatusFilter = 'active'),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  label: context.tr('inactive'),
                  isSelected: _selectedStatusFilter == 'inactive',
                  onSelected: () =>
                      setState(() => _selectedStatusFilter = 'inactive'),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  label: context.tr('choirSuspendedLabel'),
                  isSelected: _selectedStatusFilter == 'suspended',
                  onSelected: () =>
                      setState(() => _selectedStatusFilter = 'suspended'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onSelected,
  }) {
    return FilterChip(
      label: Text(
        label,
        style: mlText(
          size: 12,
          weight: FontWeight.w600,
          color: isSelected
              ? MusicLibraryColors.primary
              : MusicLibraryColors.textSecondary,
        ),
      ),
      selected: isSelected,
      onSelected: (_) => onSelected(),
      backgroundColor: MusicLibraryColors.card,
      selectedColor: MusicLibraryColors.primary.withValues(alpha: 0.08),
      checkmarkColor: MusicLibraryColors.primary,
      side: BorderSide(
        color: isSelected
            ? MusicLibraryColors.primary
            : MusicLibraryColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  List<ChoirMemberModel> _filterMembers(List<ChoirMemberModel> members) {
    final filtered = members.where((member) {
      // Status filter
      if (_selectedStatusFilter != 'all') {
        final statusMatch =
            member.status.toString().split('.').last == _selectedStatusFilter;
        if (!statusMatch) return false;
      }

      // Search filter
      if (_searchController.text.isNotEmpty) {
        final searchTerm = _searchController.text.toLowerCase();
        final memberName = _getMemberDisplayName(member).toLowerCase();
        final regNumber = member.registrationNumber.toLowerCase();
        final email = _userCache[member.userId]?.email.toLowerCase() ?? '';

        if (!memberName.contains(searchTerm) &&
            !regNumber.contains(searchTerm) &&
            !email.contains(searchTerm)) {
          return false;
        }
      }

      return true;
    }).toList();

    // Sort filtered members
    filtered.sort((a, b) {
      // First by status (active first)
      if (a.status != b.status) {
        if (a.status == MemberStatus.active) return -1;
        if (b.status == MemberStatus.active) return 1;
        if (a.status == MemberStatus.inactive &&
            b.status == MemberStatus.suspended) {
          return -1;
        }
        if (a.status == MemberStatus.suspended &&
            b.status == MemberStatus.inactive) {
          return 1;
        }
      }

      // Then by name
      return _getMemberDisplayName(a).compareTo(_getMemberDisplayName(b));
    });

    return filtered;
  }

  Widget _buildEmptyMembersState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.people_outline,
            size: 56,
            color: MusicLibraryColors.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('choirNoMembersYet'),
            style: mlText(size: 16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('choirAddFirstMemberPrompt'),
            style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.search_off,
            size: 56,
            color: MusicLibraryColors.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('choirNoMembersFound'),
            style: mlText(size: 16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('choirAdjustSearchFilters'),
            style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
          ),
          const SizedBox(height: 16),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: MusicLibraryColors.primary,
            ),
            onPressed: () {
              setState(() {
                _searchController.clear();
                _selectedStatusFilter = 'all';
              });
            },
            child: Text(context.tr('choirClearFiltersAction')),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersList(List<ChoirMemberModel> members) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
      itemCount: members.length,
      itemBuilder: (context, index) {
        final member = members[index];
        return _buildEnhancedMemberCard(member);
      },
    );
  }

  Widget _buildEnhancedMemberCard(ChoirMemberModel member) {
    final user = _userCache[member.userId];
    final memberName = _getMemberDisplayName(member);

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
          borderRadius: BorderRadius.circular(10),
          onTap: () => _handleMemberAction(member, 'view'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: _getStatusColor(member.status),
                      radius: 24,
                      child: Text(
                        _getInitials(memberName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            memberName,
                            style: mlText(size: 15, weight: FontWeight.w700),
                          ),
                          if (user?.email != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              user!.email,
                              style: mlText(
                                size: 12,
                                color: MusicLibraryColors.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              _buildStatusChip(member.status),
                              const SizedBox(width: 8),
                              _buildRoleChip(member.role),
                            ],
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (value) => _handleMemberAction(member, value),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'view',
                          child: Row(
                            children: [
                              const Icon(Icons.visibility, size: 16),
                              const SizedBox(width: 8),
                              Text(context.tr('choirViewDetailsAction')),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'message',
                          child: Row(
                            children: [
                              const Icon(Icons.message, size: 16),
                              const SizedBox(width: 8),
                              Text(context.tr('choirSendMessageAction')),
                            ],
                          ),
                        ),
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
                        PopupMenuItem(
                          value: 'remove',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.remove_circle,
                                size: 16,
                                color: Colors.red,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                context.tr('remove'),
                                style: const TextStyle(color: Colors.red),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: MusicLibraryColors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildInfoItem(
                      icon: Icons.badge_outlined,
                      label: context.tr('choirRegNumberLabel'),
                      value: member.registrationNumber,
                    ),
                    const SizedBox(width: 24),
                    _buildInfoItem(
                      icon: Icons.calendar_today,
                      label: context.tr('choirJoinedLabel'),
                      value: _formatDate(member.joinDate),
                    ),
                    if (member.outstandingFees > 0) ...[
                      const SizedBox(width: 24),
                      _buildInfoItem(
                        icon: Icons.warning,
                        label: context.tr('choirFeesLabel'),
                        value: '\$${member.outstandingFees.toStringAsFixed(2)}',
                        color: MusicLibraryColors.warning,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    } else if (parts.isNotEmpty) {
      return parts.first
          .substring(0, parts.first.length > 2 ? 2 : parts.first.length)
          .toUpperCase();
    }
    return 'M';
  }

  Widget _buildStatusChip(MemberStatus status) {
    final color = _getStatusColor(status);
    final statusText = status.toString().split('.').last;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        statusText.toUpperCase(),
        style: mlText(size: 10, weight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildRoleChip(MemberRole role) {
    final color = _getRoleColor(role);
    final roleText = role.toString().split('.').last;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        roleText.toUpperCase(),
        style: mlText(size: 10, weight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required String label,
    required String value,
    Color? color,
  }) {
    final itemColor = color ?? MusicLibraryColors.textSecondary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: itemColor),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: mlText(
                size: 10,
                weight: FontWeight.w500,
                color: itemColor,
              ),
            ),
            Text(
              value,
              style: mlText(
                size: 12,
                weight: FontWeight.w600,
                color: itemColor,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Color _getStatusColor(MemberStatus status) {
    switch (status) {
      case MemberStatus.active:
        return Colors.green;
      case MemberStatus.inactive:
        return Colors.orange;
      case MemberStatus.suspended:
        return Colors.red;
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

  void _handleMemberAction(ChoirMemberModel member, String action) {
    switch (action) {
      case 'message':
        Get.to(() => MessageScreen(member: member, choir: widget.choir));
        break;
      case 'view':
        // Convert ChoirMemberModel to the format expected by MemberDetailScreen
        final memberData = {
          'id': member.id,
          'choir_id': member.choirId,
          'user_id': member.userId,
          'registration_number': member.registrationNumber,
          'join_date': member.joinDate.toIso8601String(),
          'status': member.status.toString().split('.').last,
          'role': 'member', // Default role
          'outstanding_fees': member.outstandingFees,
          'total_paid': member.totalPaid,
          'qr_code': member.qrCode,
          'metadata': member.metadata,
          'users': {
            'id': member.userId,
            'full_name': _getMemberDisplayName(member),
            'email': _userCache[member.userId]?.email ?? '',
          },
        };
        Get.to(() => MemberDetailScreen(member: memberData));
        break;
      case 'edit':
        // Convert to format expected by EditMemberScreen
        final memberData = {
          'id': member.id,
          'choir_id': member.choirId,
          'user_id': member.userId,
          'registration_number': member.registrationNumber,
          'join_date': member.joinDate.toIso8601String(),
          'status': member.status.toString().split('.').last,
          'role': 'member', // Default role
          'outstanding_fees': member.outstandingFees,
          'total_paid': member.totalPaid,
          'qr_code': member.qrCode,
          'metadata': member.metadata,
        };
        Get.to(() => EditMemberScreen(member: memberData));
        break;
      case 'remove':
        _showRemoveMemberDialog(member);
        break;
    }
  }

  void _showAddMemberDialog() {
    final TextEditingController userIdController = TextEditingController();
    final TextEditingController regNumberController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: MusicLibraryColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          context.tr('choirAddMemberTitle'),
          style: mlText(size: 17, weight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: userIdController,
              style: mlText(size: 14),
              decoration: InputDecoration(
                labelText: context.tr('choirMemberNameIdLabel'),
                hintText: context.tr('choirEnterMemberNameIdHint'),
                prefixIcon: const Icon(
                  Icons.person,
                  color: MusicLibraryColors.textSecondary,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: regNumberController,
              style: mlText(size: 14),
              decoration: InputDecoration(
                labelText: context.tr('choirRegistrationNumberLabel'),
                hintText: context.tr('choirRegistrationNumberHint'),
                prefixIcon: const Icon(
                  Icons.numbers,
                  color: MusicLibraryColors.textSecondary,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: MusicLibraryColors.textSecondary,
            ),
            onPressed: () {
              userIdController.dispose();
              regNumberController.dispose();
              Navigator.of(context).pop();
            },
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: MusicLibraryColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              if (userIdController.text.isNotEmpty &&
                  regNumberController.text.isNotEmpty) {
                Navigator.of(context).pop();
                _addMember(userIdController.text, regNumberController.text);
              }
              userIdController.dispose();
              regNumberController.dispose();
            },
            child: Text(context.tr('add')),
          ),
        ],
      ),
    );
  }

  void _addMember(String userId, String registrationNumber) async {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );

    final success = await choirController.addMemberToChoir(
      userId: userId,
      choirId: widget.choir.id,
      registrationNumber: registrationNumber,
    );

    if (success) {
      Get.snackbar(
        context.tr('choirSuccessTitle'),
        context.tr('choirMemberAddedMessage'),
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } else {
      Get.snackbar(
        context.tr('error'),
        choirController.errorMessage ??
            context.tr('choirAddMemberFailedMessage'),
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  void _removeMember(ChoirMemberModel member) async {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );

    final success = await choirController.removeMemberFromChoir(
      memberId: member.id,
      choirId: widget.choir.id,
    );

    if (success) {
      Get.snackbar(
        context.tr('choirSuccessTitle'),
        context.tr('choirMemberRemovedMessage'),
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } else {
      Get.snackbar(
        context.tr('error'),
        choirController.errorMessage ??
            context.tr('choirRemoveMemberFailedMessage'),
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  void _showRemoveMemberDialog(ChoirMemberModel member) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('choirRemoveMemberTitle')),
        content: Text(context.tr('choirRemoveMemberConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _removeMember(member);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(
              context.tr('remove'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  // Helper method to get member display info
  Map<String, String> _getMemberDisplayInfo(AttendanceModel record) {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );

    // Find the member by member ID
    final member = choirController.choirMembers.firstWhere(
      (m) => m.id == record.memberId,
      orElse: () => ChoirMemberModel(
        id: record.memberId,
        userId: record.userId,
        choirId: record.choirId,
        registrationNumber: 'Unknown',
        joinDate: DateTime.now(),
      ),
    );

    // Get user name from cache
    final user = _userCache[record.userId];
    final displayName = user?.fullName ?? context.tr('choirUnknownMember');
    final registrationId = member.registrationNumber;

    return {'name': displayName, 'registrationId': registrationId};
  }
}
