import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/attendance_controller.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/report_controller.dart';
import '../../models/models.dart';
import '../../services/dashboard_service.dart';
import '../../services/export_service.dart';
import '../../services/user_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/music_library_theme.dart';
import '../../utils/app_translations.dart';
import '../../utils/logger.dart';
import '../../utils/responsive_utils.dart';
import '../members/edit_member_screen.dart';
import '../members/member_detail_screen.dart';
import '../messaging/message_screen.dart';
import '../reports/attendance_report_screen.dart';
import '../reports/financial_report_screen.dart';
import '../reports/membership_report_screen.dart';
import '../reports/overview_report_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/choir_settings_screen.dart';
import 'edit_choir_screen.dart';
import '../../widgets/page_column.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../utils/choir_permissions.dart';
import '../../services/event_service.dart';
import '../attendance/take_attendance_screen.dart';
import '../members/add_member_screen.dart';
import '../../services/contribution_service.dart';
import '../../utils/contribution_summary.dart';
import '../../utils/member_role_labels.dart';
import '../../utils/member_summaries.dart';
import '../../utils/admin_guard.dart';
import '../../services/member_service.dart';

part 'choir_detail_members_tab.dart';
part 'choir_detail_attendance_tab.dart';
part 'choir_detail_reports_tab.dart';
part 'choir_detail_overview_tab.dart';

class ChoirDetailScreen extends StatefulWidget {
  const ChoirDetailScreen({super.key, required this.choir});
  final ChoirModel choir;

  @override
  State<ChoirDetailScreen> createState() => _ChoirDetailScreenState();
}

class _ChoirDetailScreenState extends State<ChoirDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final UserService _userService = UserService();
  final Map<String, UserModel> _userCache = {};
  List<ActivityModel> _recentActivities = [];
  double _attendanceRate = 0.0;

  /// Date of the most recent attendance session, if there is one.
  DateTime? _lastSession;

  /// Active members with no attended session on record; null with no data.
  int? _neverAttended;

  /// Change in attendance, in percentage points, between the last 30 days and
  /// the 30 before; null when either period has no records.
  double? _attendanceTrend;
  int _eventCount = 0;

  // Members tab state
  final TextEditingController _searchController = TextEditingController();
  String _selectedStatusFilter = 'all';
  bool _isSearchActive = false;

  /// How far back the reports on the Reports tab look, in days.
  int _reportDays = 180;

  /// Each member's due, paid and outstanding contributions, by member id.
  /// Null until loaded or when they could not be loaded; then nothing is
  /// shown rather than a guess.
  Map<String, MemberContributionSummary>? _contributionFigures;

  /// The next event that is not a draft or cancelled, if there is one.
  EventModel? _nextEvent;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final choirController = Provider.of<ChoirController>(
        context,
        listen: false,
      );
      // These do not need the member list, so they start straight away.
      _loadStatistics();
      _loadRecentActivities();
      _loadContributionFigures();
      // The member list has to arrive before the profiles can be fetched.
      await choirController.selectChoir(widget.choir);
      if (mounted) await _loadMemberUserData();
    });
  }

  /// Fetches the profiles of everyone in the member list that is not cached
  /// yet, all together. Anyone who cannot be found shows as their member
  /// number instead.
  Future<void> _loadMemberUserData() async {
    final members = Provider.of<ChoirController>(
      context,
      listen: false,
    ).choirMembers;
    final missing = [
      for (final m in members)
        if (m.userId.isNotEmpty && !_userCache.containsKey(m.userId)) m.userId,
    ];
    if (missing.isEmpty) return;

    final users = await _userService.getUsersByIds(missing);
    for (final user in users) {
      _userCache[user.id] = user;
    }
    for (final m in members) {
      if (m.userId.isNotEmpty && !_userCache.containsKey(m.userId)) {
        _userCache[m.userId] = _createSampleUser(
          m.userId,
          m.registrationNumber,
        );
      }
    }
    if (mounted) setState(() {});
  }

  UserModel _createSampleUser(String userId, String registrationNumber) {
    // The profile could not be loaded. Show a neutral placeholder instead of
    // inventing a person.
    return UserModel(
      id: userId,
      email: '',
      fullName: 'Member $registrationNumber',
      phoneNumber: '',
      role: UserRole.choirMember,
      createdAt: DateTime.now(),
      isActive: true,
      suggestedChoir: '',
    );
  }

  Future<void> _loadStatistics() async {
    // Load attendance data first
    final attendanceController = Provider.of<AttendanceController>(
      context,
      listen: false,
    );
    // These do not depend on each other, so they load together.
    final events = EventService().events(widget.choir.id);
    // Loading the sessions also loads the attendance records.
    await attendanceController.loadAttendanceSessions(choirId: widget.choir.id);

    // Then calculate rates with loaded data
    final attendanceRate = await _calculateAttendanceRate();
    _computeAttendanceInsights();
    final eventList = await events;

    if (mounted) {
      setState(() {
        _attendanceRate = attendanceRate;
        // Events people can still see: not drafts, not cancelled.
        final visible = eventList
            .where((e) => !e.isDraft && !e.isCancelled)
            .toList();
        _eventCount = visible.length;
        final now = DateTime.now();
        final coming = visible.where((e) => !e.isPast(now)).toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
        _nextEvent = coming.isEmpty ? null : coming.first;
      });
    }
  }

  Future<void> _loadContributionFigures() async {
    final balances = await ContributionService().choirBalances(widget.choir.id);
    if (!mounted || balances == null) return;
    setState(() {
      _contributionFigures = summariseByMember(
        balances,
        currency: mainCurrency(balances),
      );
    });
  }

  Future<void> _loadRecentActivities() async {
    final activities = await DashboardService().recentActivities(
      widget.choir.id,
      limit: 5,
    );

    if (mounted) {
      setState(() {
        _recentActivities = activities;
      });
    }
  }

  /// Fills [_lastSession], [_neverAttended] and [_attendanceTrend] from the
  /// attendance that is already loaded.
  void _computeAttendanceInsights() {
    final attendance = Provider.of<AttendanceController>(
      context,
      listen: false,
    );
    final members = Provider.of<ChoirController>(
      context,
      listen: false,
    ).choirMembers;
    final records = attendance.attendanceRecords
        .where((r) => r.choirId == widget.choir.id)
        .toList();
    final sessions = attendance.sessions;

    _lastSession = sessions.isEmpty
        ? null
        : sessions.map((s) => s.date).reduce((a, b) => a.isAfter(b) ? a : b);

    bool attended(AttendanceModel r) => r.status != AttendanceStatus.absent;
    if (records.isEmpty) {
      _neverAttended = null;
      _attendanceTrend = null;
      return;
    }
    final seen = {for (final r in records.where(attended)) r.memberId};
    _neverAttended = members
        .where((m) => m.isActive && !seen.contains(m.id))
        .length;

    double? rate(DateTime from, DateTime to) {
      final part = records
          .where((r) => r.eventDate.isAfter(from) && !r.eventDate.isAfter(to))
          .toList();
      if (part.isEmpty) return null;
      return part.where(attended).length / part.length * 100;
    }

    final now = DateTime.now();
    final recent = rate(now.subtract(const Duration(days: 30)), now);
    final before = rate(
      now.subtract(const Duration(days: 60)),
      now.subtract(const Duration(days: 30)),
    );
    _attendanceTrend = recent == null || before == null
        ? null
        : recent - before;
  }

  // Calculate real attendance rate
  Future<double> _calculateAttendanceRate() async {
    try {
      final attendanceController = Provider.of<AttendanceController>(
        context,
        listen: false,
      );

      // Get attendance records for this choir
      final attendanceRecords = attendanceController.attendanceRecords
          .where((record) => record.choirId == widget.choir.id)
          .toList();

      Logger.debug('Calculating attendance rate for choir ${widget.choir.id}');
      Logger.debug('Found ${attendanceRecords.length} attendance records');
      Logger.debug(
        'All records: ${attendanceController.attendanceRecords.length}',
      );

      if (attendanceRecords.isEmpty) {
        Logger.debug('No attendance records found for this choir');
        // Return -1 to indicate no data (we'll handle this in the UI)
        return -1.0;
      }

      // Calculate attendance rate from actual records
      final presentCount = attendanceRecords
          .where(
            (r) =>
                r.status == AttendanceStatus.present ||
                r.status == AttendanceStatus.late,
          )
          .length;
      final totalRecords = attendanceRecords.length;

      final rate = totalRecords > 0
          ? (presentCount / totalRecords) * 100.0
          : 0.0;

      Logger.debug(
        'Present/Late: $presentCount, Total: $totalRecords, Rate: $rate%',
      );

      return rate;
    } catch (e) {
      Logger.error('Error calculating attendance rate', e);
      return -1.0; // Return -1 to indicate error/no data
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// The account Admin and the choir's own admin and leader may do anything
  /// here; everyone else only what their roles in this choir allow.
  bool get _isOwner {
    final auth = context.read<AuthController>();
    return auth.isAdmin ||
        widget.choir.leaderId == auth.currentUser?.id ||
        widget.choir.adminId == auth.currentUser?.id;
  }

  bool _allowed(ChoirPermission permission) =>
      _isOwner ||
      context.read<MyChoirPermissions>().can(permission, widget.choir.id);

  bool get _canManageMembers => _allowed(ChoirPermission.manageMembers);
  bool get _canSeeMembers =>
      _canManageMembers || _allowed(ChoirPermission.approveJoinRequests);
  bool get _canSeeAttendance =>
      _allowed(ChoirPermission.takeAttendance) ||
      _allowed(ChoirPermission.viewReports);
  bool get _canSeeReports => _allowed(ChoirPermission.viewReports);

  Widget _noAccess() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.lock_outline,
            size: 56,
            color: MusicLibraryColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('accessRestricted'),
            style: mlText(size: 16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr('noPermission'),
            textAlign: TextAlign.center,
            style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Rebuild when the person's roles finish loading.
    context.watch<MyChoirPermissions>();
    return Scaffold(
      backgroundColor: MusicLibraryColors.background,
      appBar: AppBar(
        backgroundColor: MusicLibraryColors.card,
        foregroundColor: MusicLibraryColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.choir.name,
          style: mlText(size: 17, weight: FontWeight.w700),
        ),
        actions: [
          Consumer<AuthController>(
            builder: (context, authController, child) {
              final canEdit = _canManageMembers;

              if (!canEdit) return const SizedBox.shrink();

              return PopupMenuButton<String>(
                onSelected: _handleAction,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        const Icon(Icons.edit),
                        const SizedBox(width: 8),
                        Text(context.tr('choirEditAction')),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: Row(
                      children: [
                        const Icon(Icons.settings),
                        const SizedBox(width: 8),
                        Text(context.tr('settings')),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: MusicLibraryColors.primary,
          labelColor: MusicLibraryColors.primary,
          unselectedLabelColor: MusicLibraryColors.textSecondary,
          labelStyle: mlText(size: 14, weight: FontWeight.w600),
          unselectedLabelStyle: mlText(size: 14, weight: FontWeight.w500),
          tabs: [
            Tab(text: context.tr('overview')),
            Tab(text: context.tr('members')),
            Tab(text: context.tr('attendance')),
            Tab(text: context.tr('reports')),
          ],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: MusicLibraryColors.backgroundGradient,
        ),
        child: PageColumn(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildOverviewTab(),
              _canSeeMembers ? _buildMembersTab() : _noAccess(),
              _canSeeAttendance ? _buildAttendanceTab() : _noAccess(),
              _canSeeReports ? _buildReportsTab() : _noAccess(),
            ],
          ),
        ),
      ),
      floatingActionButton: Consumer<AuthController>(
        builder: (context, authController, child) {
          final canManage = _canManageMembers;

          if (!canManage) return const SizedBox.shrink();

          return FloatingActionButton(
            backgroundColor: MusicLibraryColors.primary,
            onPressed: _showAddMemberDialog,
            tooltip: context.tr('choirAddMemberTooltip'),
            child: const Icon(Icons.person_add, color: Colors.white),
          );
        },
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  /// Get the current choir - uses the selected choir from controller if available,
  /// otherwise falls back to the original widget choir
  ChoirModel _getCurrentChoir() {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    return choirController.selectedChoir ?? widget.choir;
  }

  void _handleAction(String action) async {
    switch (action) {
      case 'edit':
        final result = await Get.to(() => EditChoirScreen(choir: widget.choir));
        if (!mounted) return;
        if (result == true) {
          // Refresh the current screen or reload choir data
          final choirController = Provider.of<ChoirController>(
            context,
            listen: false,
          );
          await choirController.loadChoirs();
          if (!mounted) return;

          // Find and select the updated choir from the loaded choirs
          final updatedChoir = choirController.choirs.firstWhere(
            (choir) => choir.id == widget.choir.id,
            orElse: () => widget.choir,
          );
          choirController.selectChoir(updatedChoir);

          setState(() {}); // Trigger rebuild to show updated data
        }
        break;
      case 'settings':
        Get.to(() => ChoirSettingsScreen(choir: widget.choir));
        break;
    }
  }
}
