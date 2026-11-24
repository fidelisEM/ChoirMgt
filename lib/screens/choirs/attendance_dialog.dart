import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../controllers/attendance_controller.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/logger.dart';

// Attendance Dialog Widget
class AttendanceDialog extends StatefulWidget {
  const AttendanceDialog({
    super.key,
    required this.choir,
    this.onAttendanceSaved,
    required this.userCache,
  });
  final ChoirModel choir;
  final VoidCallback? onAttendanceSaved;
  final Map<String, UserModel> userCache;

  @override
  State<AttendanceDialog> createState() => _AttendanceDialogState();
}

class _AttendanceDialogState extends State<AttendanceDialog>
    with TickerProviderStateMixin {
  final Map<String, AttendanceStatus> _attendance = {};
  final Map<String, String> _notes = {};
  final Set<String> _selectedMembers = {};
  String _selectedEvent = 'Sunday Service';
  DateTime _selectedDate = DateTime.now();
  final DateTime _selectedTime = DateTime.now();
  String _sessionTitle = '';
  final String _sessionDescription = '';
  final int _graceMinutes = 15;
  bool _isLoading = false;
  AttendanceSessionModel? _currentSession;

  // Search and filter
  String _searchQuery = '';
  AttendanceStatus? _statusFilter;
  bool _isSelectionMode = false;
  final TextEditingController _searchController = TextEditingController();

  // Animation controllers
  late AnimationController _saveAnimationController;
  late AnimationController _searchAnimationController;

  final List<String> _eventTypes = [
    'Sunday Service',
    'Practice Session',
    'Special Event',
    'Wedding',
    'Funeral',
    'Conference',
  ];

  final Map<String, EventType> _eventTypeMap = {
    'Sunday Service': EventType.service,
    'Practice Session': EventType.rehearsal,
    'Special Event': EventType.other,
    'Wedding': EventType.other,
    'Funeral': EventType.other,
    'Conference': EventType.meeting,
  };

  @override
  void initState() {
    super.initState();
    _sessionTitle = _selectedEvent;
    _loadMembers();
    _initializeAnimations();
    _searchController.addListener(_onSearchChanged);
    // Don't create session immediately - wait until save
  }

  @override
  void dispose() {
    _saveAnimationController.dispose();
    _searchAnimationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _initializeAnimations() {
    _saveAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _searchAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
  }

  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text;
    });
  }

  void _loadMembers() {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final members = choirController.choirMembers;

    for (var member in members) {
      _attendance[member.id] = AttendanceStatus.absent;
    }
  }

  Future<void> _updateSessionDetails() async {
    if (_currentSession != null) {
      final attendanceController = Provider.of<AttendanceController>(
        context,
        listen: false,
      );

      try {
        // Update the session with new details
        final updatedSession = AttendanceSessionModel(
          id: _currentSession!.id,
          choirId: _currentSession!.choirId,
          title: _sessionTitle, // Use updated title
          eventType:
              _eventTypeMap[_selectedEvent] ??
              EventType.other, // Use updated event type
          leaderId: _currentSession!.leaderId,
          date: _selectedDate,
          startTime: _selectedTime,
          endTime: _currentSession!.endTime,
          description: _sessionDescription,
          graceMinutes: _graceMinutes,
          isActive: _currentSession!.isActive,
          createdAt: _currentSession!.createdAt,
        );

        // Update the session in the controller's list
        final sessionIndex = attendanceController.sessions.indexWhere(
          (s) => s.id == _currentSession!.id,
        );
        if (sessionIndex != -1) {
          attendanceController.sessions[sessionIndex] = updatedSession;
          _currentSession = updatedSession;
        }

        // Successfully updated session
      } catch (e) {
        // Error updating session details
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final isWideScreen = screenWidth > 600;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: isWideScreen ? screenWidth * 0.85 : screenWidth * 0.95,
        height: screenHeight * 0.85,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, AppColors.primary.withAlpha(10)],
          ),
        ),
        child: Column(
          children: [
            // Enhanced Header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primary.withAlpha(200)],
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(40),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.how_to_reg,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('takeAttendance'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          widget.choir.name,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withAlpha(200),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withAlpha(40),
                    ),
                  ),
                ],
              ),
            ),

            // Content Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Event and Date Selection with improved design
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.withAlpha(60)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('choirSessionDetailsLabel'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey[700],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _selectedEvent,
                                  decoration: InputDecoration(
                                    labelText: context.tr(
                                      'choirEventTypeLabel',
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.event,
                                      color: AppColors.primary,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                  items: _eventTypes
                                      .map(
                                        (event) => DropdownMenuItem(
                                          value: event,
                                          child: Text(
                                            event,
                                            style: const TextStyle(
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (value) {
                                    setState(() {
                                      _selectedEvent =
                                          value ?? 'Sunday Service';
                                      _sessionTitle = _selectedEvent;
                                    });
                                    _updateSessionDetails();
                                  },
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: InkWell(
                                  onTap: _selectDate,
                                  child: Container(
                                    height: 56,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: Colors.grey.withAlpha(120),
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.calendar_today,
                                          color: AppColors.primary,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                context.tr('date'),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey,
                                                ),
                                              ),
                                              Text(
                                                '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Enhanced Search and Filter Section
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.withAlpha(60)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.search,
                                color: AppColors.primary,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                context.tr('choirSearchFilterLabel'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey[700],
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                onPressed: () {
                                  setState(() {
                                    _isSelectionMode = !_isSelectionMode;
                                    if (!_isSelectionMode) {
                                      _selectedMembers.clear();
                                    }
                                  });
                                },
                                icon: Icon(
                                  _isSelectionMode
                                      ? Icons.close
                                      : Icons.checklist,
                                  color: AppColors.primary,
                                ),
                                tooltip: _isSelectionMode
                                    ? context.tr(
                                        'choirExitSelectionModeTooltip',
                                      )
                                    : context.tr(
                                        'choirEnableSelectionModeTooltip',
                                      ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Search Bar
                          TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: context.tr('choirSearchMembersHint'),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: AppColors.primary,
                              ),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {
                                          _searchQuery = '';
                                        });
                                      },
                                      icon: const Icon(Icons.clear),
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              filled: true,
                              fillColor: Colors.white,
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Filter Chips
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _buildFilterChip(
                                  context.tr('choirAllFilterLabel'),
                                  null,
                                  _statusFilter == null,
                                  () => setState(() => _statusFilter = null),
                                ),
                                const SizedBox(width: 8),
                                _buildFilterChip(
                                  context.tr('choirPresentLabel'),
                                  AttendanceStatus.present,
                                  _statusFilter == AttendanceStatus.present,
                                  () => setState(
                                    () => _statusFilter =
                                        AttendanceStatus.present,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildFilterChip(
                                  context.tr('choirLateLabel'),
                                  AttendanceStatus.late,
                                  _statusFilter == AttendanceStatus.late,
                                  () => setState(
                                    () => _statusFilter = AttendanceStatus.late,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildFilterChip(
                                  context.tr('choirAbsentLabel'),
                                  AttendanceStatus.absent,
                                  _statusFilter == AttendanceStatus.absent,
                                  () => setState(
                                    () =>
                                        _statusFilter = AttendanceStatus.absent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Bulk Actions (shown when in selection mode)
                    if (_isSelectionMode && _selectedMembers.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withAlpha(20),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primary.withAlpha(80),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.group,
                                  color: AppColors.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${context.tr('choirBulkActionsLabel')} (${_selectedMembers.length} ${context.tr('choirSelectedLabel')})',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[700],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _buildBulkActionChip(
                                  context.tr('choirMarkPresentLabel'),
                                  Icons.check_circle,
                                  Colors.green,
                                  () => _bulkUpdateAttendance(
                                    AttendanceStatus.present,
                                  ),
                                ),
                                _buildBulkActionChip(
                                  context.tr('choirMarkLateLabel'),
                                  Icons.access_time,
                                  Colors.orange,
                                  () => _bulkUpdateAttendance(
                                    AttendanceStatus.late,
                                  ),
                                ),
                                _buildBulkActionChip(
                                  context.tr('choirMarkAbsentLabel'),
                                  Icons.cancel,
                                  Colors.grey,
                                  () => _bulkUpdateAttendance(
                                    AttendanceStatus.absent,
                                  ),
                                ),
                                _buildBulkActionChip(
                                  context.tr('choirSelectAllVisibleLabel'),
                                  Icons.select_all,
                                  AppColors.primary,
                                  _selectAllVisible,
                                ),
                                _buildBulkActionChip(
                                  context.tr('choirClearSelectionLabel'),
                                  Icons.clear,
                                  Colors.red,
                                  () =>
                                      setState(() => _selectedMembers.clear()),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Quick Actions (always visible)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withAlpha(20),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('quickActions'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey[700],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              _buildQuickActionChip(
                                context.tr('choirAllPresentLabel'),
                                Icons.check_circle,
                                Colors.green,
                                () => _updateAllAttendance(
                                  AttendanceStatus.present,
                                ),
                              ),
                              _buildQuickActionChip(
                                context.tr('choirAllLateLabel'),
                                Icons.access_time,
                                Colors.orange,
                                () =>
                                    _updateAllAttendance(AttendanceStatus.late),
                              ),
                              _buildQuickActionChip(
                                context.tr('choirAllAbsentLabel'),
                                Icons.cancel,
                                Colors.grey,
                                () => _updateAllAttendance(
                                  AttendanceStatus.absent,
                                ),
                              ),
                              _buildQuickActionChip(
                                context.tr('choirResetAllLabel'),
                                Icons.refresh,
                                AppColors.primary,
                                () {
                                  setState(() {
                                    _attendance.clear();
                                    _selectedMembers.clear();
                                  });
                                },
                              ),
                              _buildQuickActionChip(
                                context.tr('choirSmartDefaultsLabel'),
                                Icons.auto_awesome,
                                Colors.purple,
                                _applySmartDefaults,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Enhanced Members List
                    SizedBox(
                      height: 400,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.withAlpha(60)),
                        ),
                        child: Column(
                          children: [
                            // Members Header
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.grey[50],
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(12),
                                  topRight: Radius.circular(12),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.people,
                                    color: AppColors.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    context.tr('members'),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey[700],
                                    ),
                                  ),
                                  const Spacer(),
                                  Consumer<ChoirController>(
                                    builder: (context, controller, child) {
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withAlpha(
                                            40,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          '${controller.choirMembers.length} ${context.tr('choirTotalLabel')}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            // Members List
                            Expanded(
                              child: Consumer<ChoirController>(
                                builder: (context, controller, child) {
                                  final allMembers = controller.choirMembers;
                                  final filteredMembers = _getFilteredMembers(
                                    allMembers,
                                  );

                                  if (allMembers.isEmpty) {
                                    return Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.people_outline,
                                            size: 48,
                                            color: Colors.grey,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            context.tr('choirNoMembersFound'),
                                            style: const TextStyle(
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  if (filteredMembers.isEmpty &&
                                      _searchQuery.isNotEmpty) {
                                    return Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.search_off,
                                            size: 48,
                                            color: Colors.grey,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            context.tr(
                                              'choirNoMembersMatchingSearch',
                                            ),
                                            style: const TextStyle(
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  return ListView.builder(
                                    padding: const EdgeInsets.all(8),
                                    itemCount: filteredMembers.length,
                                    itemBuilder: (context, index) {
                                      final member = filteredMembers[index];
                                      final status =
                                          _attendance[member.id] ??
                                          AttendanceStatus.absent;
                                      final isSelected = _selectedMembers
                                          .contains(member.id);

                                      return AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        margin: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? AppColors.primary.withAlpha(20)
                                              : Colors.grey[25],
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: isSelected
                                                ? AppColors.primary.withAlpha(
                                                    100,
                                                  )
                                                : _getAttendanceColor(
                                                    status,
                                                  ).withAlpha(60),
                                            width: isSelected ? 2 : 1,
                                          ),
                                        ),
                                        child: ExpansionTile(
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          leading: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (_isSelectionMode) ...[
                                                Checkbox(
                                                  value: isSelected,
                                                  onChanged: (bool? value) {
                                                    setState(() {
                                                      if (value == true) {
                                                        _selectedMembers.add(
                                                          member.id,
                                                        );
                                                      } else {
                                                        _selectedMembers.remove(
                                                          member.id,
                                                        );
                                                      }
                                                    });
                                                  },
                                                  activeColor:
                                                      AppColors.primary,
                                                ),
                                                const SizedBox(width: 8),
                                              ],
                                              _buildMemberAvatar(
                                                member,
                                                status,
                                              ),
                                            ],
                                          ),
                                          title: Text(
                                            _getMemberDisplayName(member),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                            ),
                                          ),
                                          subtitle: Text(
                                            '${context.tr('choirIdLabelPrefix')} ${member.registrationNumber}',
                                            style: TextStyle(
                                              color: Colors.grey[600],
                                              fontSize: 13,
                                            ),
                                          ),
                                          trailing: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  _getAttendanceColor(status),
                                                  _getAttendanceColor(
                                                    status,
                                                  ).withAlpha(200),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  _getStatusIcon(status),
                                                  color: Colors.white,
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  _getStatusText(status),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          children: [
                                            Container(
                                              margin: const EdgeInsets.fromLTRB(
                                                16,
                                                0,
                                                16,
                                                16,
                                              ),
                                              padding: const EdgeInsets.all(16),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: Colors.grey.withAlpha(
                                                    40,
                                                  ),
                                                ),
                                              ),
                                              child: Column(
                                                children: [
                                                  Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceEvenly,
                                                    children: [
                                                      _buildEnhancedStatusButton(
                                                        context.tr(
                                                          'choirPresentLabel',
                                                        ),
                                                        Icons.check_circle,
                                                        AttendanceStatus
                                                            .present,
                                                        member.id,
                                                      ),
                                                      _buildEnhancedStatusButton(
                                                        context.tr(
                                                          'choirLateLabel',
                                                        ),
                                                        Icons.access_time,
                                                        AttendanceStatus.late,
                                                        member.id,
                                                      ),
                                                      _buildEnhancedStatusButton(
                                                        context.tr(
                                                          'choirAbsentLabel',
                                                        ),
                                                        Icons.cancel,
                                                        AttendanceStatus.absent,
                                                        member.id,
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 12),
                                                  TextField(
                                                    decoration: InputDecoration(
                                                      labelText: context.tr(
                                                        'choirNotesOptionalLabel',
                                                      ),
                                                      border: OutlineInputBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                      ),
                                                      isDense: true,
                                                      prefixIcon: const Icon(
                                                        Icons.note_alt,
                                                        color:
                                                            AppColors.primary,
                                                      ),
                                                    ),
                                                    onChanged: (value) {
                                                      _notes[member.id] = value;
                                                    },
                                                    maxLines: 2,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  );
                                },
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

            // Enhanced Session Summary
            Container(
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primary.withAlpha(30),
                    AppColors.primary.withAlpha(10),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primary.withAlpha(60)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.analytics,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.tr('choirSessionSummaryLabel'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildEnhancedSummaryItem(
                        context.tr('choirPresentLabel'),
                        _attendance.values
                            .where((s) => s == AttendanceStatus.present)
                            .length,
                        Colors.green,
                        Icons.check_circle,
                      ),
                      _buildEnhancedSummaryItem(
                        context.tr('choirLateLabel'),
                        _attendance.values
                            .where((s) => s == AttendanceStatus.late)
                            .length,
                        Colors.orange,
                        Icons.access_time,
                      ),
                      _buildEnhancedSummaryItem(
                        context.tr('choirAbsentLabel'),
                        _attendance.values
                            .where((s) => s == AttendanceStatus.absent)
                            .length,
                        Colors.grey,
                        Icons.cancel,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Enhanced Action Buttons
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                      label: Text(context.tr('cancel')),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(color: Colors.grey.withAlpha(120)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isLoading ? null : _saveAttendance,
                      icon: _isLoading
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save),
                      label: Text(
                        _isLoading
                            ? context.tr('choirSavingLabel')
                            : context.tr('choirSaveAttendanceLabel'),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );

    if (date != null) {
      setState(() => _selectedDate = date);
    }
  }

  Color _getAttendanceColor(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return Colors.green;
      case AttendanceStatus.late:
        return Colors.orange;
      case AttendanceStatus.absent:
        return Colors.grey;
    }
  }

  String _getStatusText(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return context.tr('choirPresentLabel');
      case AttendanceStatus.late:
        return context.tr('choirLateLabel');
      case AttendanceStatus.absent:
        return context.tr('choirAbsentLabel');
    }
  }

  Future<void> _saveAttendance() async {
    setState(() => _isLoading = true);

    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final attendanceController = Provider.of<AttendanceController>(
      context,
      listen: false,
    );
    final authController = Provider.of<AuthController>(context, listen: false);
    const uuid = Uuid();

    try {
      // First create the session with current event type and title
      final sessionSuccess = await attendanceController.createAttendanceSession(
        choirId: widget.choir.id,
        title: _sessionTitle, // Use current title based on selected event type
        eventType: _eventTypeMap[_selectedEvent] ?? EventType.other,
        leaderId: authController.currentUser?.id ?? 'unknown',
        date: _selectedDate,
        startTime: _selectedTime,
        description: _sessionDescription,
        graceMinutes: _graceMinutes,
      );

      final createdSession = attendanceController.lastCreatedSession;
      if (!sessionSuccess || createdSession == null) {
        throw Exception('Failed to create attendance session');
      }
      // Records must reference the session that was actually created.
      final sessionId = createdSession.id;

      // Create attendance records for all members
      final attendanceRecords = <AttendanceModel>[];
      final now = DateTime.now();

      for (var member in choirController.choirMembers) {
        final status = _attendance[member.id] ?? AttendanceStatus.absent;
        final note = _notes[member.id] ?? '';

        final record = AttendanceModel(
          id: uuid.v4(),
          sessionId: sessionId,
          memberId: member.id,
          userId: member.userId,
          choirId: widget.choir.id,
          eventDate: _selectedDate,
          status: status,
          recordedBy: authController.currentUser?.id ?? 'unknown',
          recordedAt: now,
          notes: note.isEmpty ? _selectedEvent : note,
        );

        attendanceRecords.add(record);
      }

      Logger.debug(
        'About to save ${attendanceRecords.length} attendance records',
      );
      for (var record in attendanceRecords) {
        Logger.debug(
          'Record - Member: ${record.memberId}, Status: ${record.status}, Choir: ${record.choirId}',
        );
      }

      // Save attendance records
      final success = await attendanceController.recordAttendanceBatch(
        attendanceRecords,
      );

      Logger.debug('Attendance save success: $success');

      if (success) {
        final present = _attendance.values
            .where((status) => status == AttendanceStatus.present)
            .length;
        final late = _attendance.values
            .where((status) => status == AttendanceStatus.late)
            .length;
        final absent = _attendance.values
            .where((status) => status == AttendanceStatus.absent)
            .length;
        final total = _attendance.length;

        // Refresh attendance data
        await attendanceController.loadChoirAttendance(widget.choir.id);
        await attendanceController.loadAttendanceSessions(
          choirId: widget.choir.id,
        );

        // Call the callback to refresh the parent screen
        widget.onAttendanceSaved?.call();

        if (mounted) {
          Navigator.of(context).pop();
        }

        Get.snackbar(
          context.tr('choirAttendanceSavedTitle'),
          '${context.tr('choirRecordedPrefix')} $present ${context.tr('choirPresentLabel').toLowerCase()}, $late ${context.tr('choirLateLabel').toLowerCase()}, $absent ${context.tr('choirAbsentLabel').toLowerCase()} (${context.tr('choirTotalLabel')}: $total) ${context.tr('choirForEventSuffix')} $_selectedEvent',
          backgroundColor: AppColors.success,
          colorText: Colors.white,
          duration: const Duration(seconds: 5),
        );
      } else {
        Get.snackbar(
          context.tr('error'),
          context.tr('choirSaveAttendanceFailedMessage'),
          backgroundColor: AppColors.error,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      Get.snackbar(
        context.tr('error'),
        '${context.tr('choirErrorSavingAttendancePrefix')} $e',
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  String _getMemberDisplayName(ChoirMemberModel member) {
    final user = widget.userCache[member.userId];
    if (user != null) {
      return user.fullName;
    }

    // Fallback to registration number if user data is not available
    return '${context.tr('choirMemberFallbackPrefix')} ${member.registrationNumber}';
  }

  Widget _buildQuickActionChip(
    String label,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getStatusIcon(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return Icons.check_circle;
      case AttendanceStatus.late:
        return Icons.access_time;
      case AttendanceStatus.absent:
        return Icons.cancel;
    }
  }

  Widget _buildEnhancedStatusButton(
    String label,
    IconData icon,
    AttendanceStatus status,
    String memberId,
  ) {
    final isSelected = _attendance[memberId] == status;
    final color = _getAttendanceColor(status);

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _attendance[memberId] = status;
          });
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(colors: [color, color.withAlpha(200)])
                : null,
            color: isSelected ? null : color.withAlpha(30),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color : color.withAlpha(100),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? Colors.white : color, size: 20),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : color,
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEnhancedSummaryItem(
    String label,
    int count,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [color, color.withAlpha(180)]),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: Colors.white, size: 16),
          ),
          const SizedBox(height: 8),
          Text(
            count.toString(),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // Search and Filter Methods
  List<ChoirMemberModel> _getFilteredMembers(List<ChoirMemberModel> members) {
    final filtered = members.where((member) {
      final memberName = _getMemberDisplayName(member).toLowerCase();
      final registrationNumber = member.registrationNumber.toLowerCase();
      final searchLower = _searchQuery.toLowerCase();

      // Search filter
      final matchesSearch =
          _searchQuery.isEmpty ||
          memberName.contains(searchLower) ||
          registrationNumber.contains(searchLower);

      // Status filter
      final memberStatus = _attendance[member.id] ?? AttendanceStatus.absent;
      final matchesStatus =
          _statusFilter == null || memberStatus == _statusFilter;

      return matchesSearch && matchesStatus;
    }).toList();

    // Sort by name for better UX
    filtered.sort(
      (a, b) => _getMemberDisplayName(a).compareTo(_getMemberDisplayName(b)),
    );

    return filtered;
  }

  Widget _buildFilterChip(
    String label,
    AttendanceStatus? status,
    bool isSelected,
    VoidCallback onTap,
  ) {
    final color = status != null
        ? _getAttendanceColor(status)
        : AppColors.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? color.withAlpha(40) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? color : Colors.grey.withAlpha(100),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status != null) ...[
              Icon(_getStatusIcon(status), color: color, size: 14),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected ? color : Colors.grey[600],
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Bulk Action Methods
  Widget _buildBulkActionChip(
    String label,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withAlpha(80)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _bulkUpdateAttendance(AttendanceStatus status) {
    setState(() {
      for (final memberId in _selectedMembers) {
        _attendance[memberId] = status;
      }
      _selectedMembers.clear();
      _isSelectionMode = false;
    });

    // Show feedback
    final statusText = _getStatusText(status);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${context.tr('choirMarkedPrefix')} ${_selectedMembers.length} ${context.tr('members').toLowerCase()} ${context.tr('choirAsStatusSuffix')} $statusText',
        ),
        backgroundColor: _getAttendanceColor(status),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _selectAllVisible() {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final filteredMembers = _getFilteredMembers(choirController.choirMembers);

    setState(() {
      for (final member in filteredMembers) {
        _selectedMembers.add(member.id);
      }
    });
  }

  void _updateAllAttendance(AttendanceStatus status) {
    setState(() {
      final choirController = Provider.of<ChoirController>(
        context,
        listen: false,
      );
      final members = choirController.choirMembers;

      for (final member in members) {
        _attendance[member.id] = status;
      }
    });

    _saveAnimationController.forward().then((_) {
      _saveAnimationController.reverse();
    });
  }

  void _applySmartDefaults() {
    // Simulate smart defaults based on historical attendance patterns
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final members = choirController.choirMembers;

    setState(() {
      for (final member in members) {
        // Simple logic: members with good attendance history default to present
        // This would normally use real historical data
        final attendanceRate = member.attendanceRate;
        if (attendanceRate > 0.8) {
          _attendance[member.id] = AttendanceStatus.present;
        } else if (attendanceRate > 0.5) {
          _attendance[member.id] = AttendanceStatus.late;
        } else {
          _attendance[member.id] = AttendanceStatus.absent;
        }
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr('choirSmartDefaultsAppliedMessage')),
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildMemberAvatar(ChoirMemberModel member, AttendanceStatus status) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _getAttendanceColor(status),
            _getAttendanceColor(status).withAlpha(180),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: _getAttendanceColor(status).withAlpha(40),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          member.registrationNumber.length > 2
              ? member.registrationNumber.substring(
                  member.registrationNumber.length - 2,
                )
              : member.registrationNumber,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
