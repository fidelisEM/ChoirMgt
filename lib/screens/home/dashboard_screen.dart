import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../widgets/join_status_card.dart';
import '../../widgets/pending_requests_card.dart';
import '../../services/dashboard_service.dart';
import '../../utils/member_summaries.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/logger.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/custom_widgets.dart';
import '../../widgets/language_selector.dart';
import '../../widgets/navigation/app_sidebar.dart';
import '../../widgets/navigation/app_top_header.dart';
import '../attendance/attendance_screen.dart';
import '../auth/login_screen.dart';
import '../choirs/choir_list_screen.dart';
import '../communication/compose_message_screen.dart';
import '../communication/messages_list_screen.dart';
import '../members/add_member_screen.dart';
import '../members/members_list_screen.dart';
import '../payments/basic_payments_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/edit_profile_screen.dart';
import '../settings/settings_screen.dart';
import '../../widgets/page_column.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../utils/choir_permissions.dart';
import '../member/announcements_screen.dart';
import '../member/my_attendance_screen.dart';
import '../member/my_contributions_screen.dart';
import '../../widgets/member_summary_card.dart';
import '../../widgets/member_requests_card.dart';
import '../../widgets/my_membership_card.dart';
import '../../widgets/my_requests_card.dart';
import '../events/events_screen.dart';
import '../../widgets/upcoming_events_card.dart';
import '../projects/projects_screen.dart';
import '../../widgets/projects_summary_card.dart';
import '../governance/governance_screen.dart';
import '../community/community_screen.dart';
import '../music/music_hub_screen.dart';
import '../notifications/notifications_screen.dart';
import '../../controllers/notification_controller.dart';
import '../admin/account_roles_screen.dart';
import '../../widgets/pending_choir_requests_card.dart';
import '../choirs/choir_requests_screen.dart';
import '../../widgets/choir_get_started_card.dart';
import '../../widgets/treasurer_snapshot_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  Timer? _accessTimer;
  int _selectedIndex = 0;
  late final NotificationController _notifications;
  late AnimationController _dashboardController;
  late Animation<double> _fadeIn;
  late Animation<Offset> _slideIn;

  // Dashboard figures. A null means the figure could not be worked out; the
  // card then shows "—" instead of a guess.
  int _totalMembers = 0;
  int _activeChoirs = 0;
  double? _attendancePercent;
  String? _collections;
  int? _upcomingEvents;
  int _incompleteChoirs = 0;
  List<ActivityModel> _recentActivities = [];
  bool _isDashboardLoading = true;

  List<NavItem> _getNavItems(BuildContext context) => [
    NavItem(
      icon: Icons.dashboard_rounded,
      label: context.tr('dashboard'),
      color: AppColors.primary,
    ),
    // Was a music note, easy to mistake for the Music tab at a glance.
    NavItem(
      icon: Icons.church_rounded,
      label: context.tr('choirs'),
      color: Colors.deepOrange,
    ),
    NavItem(
      icon: Icons.people_rounded,
      label: context.tr('members'),
      color: Colors.blue,
    ),
    NavItem(
      icon: Icons.library_music_rounded,
      label: context.tr('dashMusic'),
      color: Colors.purple,
    ),
    NavItem(
      icon: Icons.check_circle_rounded,
      label: context.tr('attendance'),
      color: Colors.green,
    ),
    NavItem(
      icon: Icons.payment_rounded,
      label: context.tr('payments'),
      color: Colors.amber.shade800,
    ),
    NavItem(
      icon: Icons.analytics_rounded,
      label: context.tr('reports'),
      color: Colors.teal,
    ),
    NavItem(
      icon: Icons.campaign_rounded,
      label: context.tr('portalAnnouncements'),
      color: Colors.pink,
    ),
    NavItem(
      icon: Icons.event_rounded,
      label: context.tr('evEvents'),
      color: Colors.red,
    ),
    NavItem(
      icon: Icons.assignment_rounded,
      label: context.tr('pjProjects'),
      color: Colors.brown,
    ),
    NavItem(
      icon: Icons.gavel_rounded,
      label: context.tr('gvGovernance'),
      color: Colors.deepPurple,
    ),
    // Was a two-person icon, too close to Members' people icon at a glance.
    NavItem(
      icon: Icons.diversity_3_rounded,
      label: context.tr('cmCommunity'),
      color: Colors.lightGreen.shade700,
    ),
  ];

  static const int _tabCount = 12;

  /// Tabs this person may open, in menu order. Locked tabs are left out
  /// rather than shown greyed out.
  List<int> _visibleTabs(UserModel user) => [
    for (var i = 0; i < _tabCount; i++)
      if (_canAccessTab(user, i)) i,
  ];

  /// The menu entry for tab [i], for [user]: attendance and payments read as
  /// "My ..." for people who only see their own records.
  NavItem _navItemForIndex(UserModel user, int i) {
    final all = _getNavItems(context);
    if (i == 4 && !_can(user, ChoirPermission.takeAttendance)) {
      return NavItem(
        icon: all[i].icon,
        label: context.tr('portalMyAttendance'),
        color: all[i].color,
      );
    }
    if (i == 5 && !_can(user, ChoirPermission.managePayments)) {
      return NavItem(
        icon: all[i].icon,
        label: context.tr('portalMyContributions'),
        color: all[i].color,
      );
    }
    return all[i];
  }

  /// The menu entries for [user], in menu order (see [_navItemForIndex]).
  List<NavItem> _navItemsFor(UserModel user) => [
    for (final i in _visibleTabs(user)) _navItemForIndex(user, i),
  ];

  /// Which tabs sit in the phone bar's fixed slots, before "More": the ones
  /// used daily by most roles (attendance, payments) rather than strictly
  /// menu order - Choirs/Members/Reports/etc. are no less reachable, just a
  /// tap away under More instead of occupying a primary slot.
  static const List<int> _bottomNavPriority = [
    0, // Dashboard
    4, // Attendance
    5, // Payments
    3, // Music
    1, // Choirs
    2, // Members
    6, // Reports
    7, // Announcements
    8, // Events
    9, // Projects
    10, // Governance
    11, // Community
  ];

  /// [_visibleTabs], reordered for the phone bar by [_bottomNavPriority].
  List<int> _bottomNavTabs(UserModel user) {
    final visible = _visibleTabs(user).toSet();
    return [
      for (final i in _bottomNavPriority)
        if (visible.contains(i)) i,
    ];
  }

  @override
  void initState() {
    super.initState();
    _notifications = context.read<NotificationController>();
    _setupAnimations();
    WidgetsBinding.instance.addObserver(this);
    // What a person may do is read from the database on every request, so a
    // demotion applies there at once. This keeps the screen in step: it looks
    // again every minute and whenever the app comes back to the front.
    _accessTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _refreshAccess(),
    );

    // Defer loading until after build is complete
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDashboardData();
      if (mounted) _notifications.start();
    });
  }

  void _setupAnimations() {
    _dashboardController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _dashboardController, curve: Curves.easeInOut),
    );

    _slideIn = Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _dashboardController,
            curve: Curves.easeOutCubic,
          ),
        );

    _dashboardController.forward();
  }

  Future<void> _loadDashboardData() async {
    try {
      setState(() {
        _isDashboardLoading = true;
      });

      final authController = Provider.of<AuthController>(
        context,
        listen: false,
      );
      final user = authController.currentUser;

      if (user == null) {
        if (mounted) setState(() => _isDashboardLoading = false);
        return;
      }

      final choirController = Provider.of<ChoirController>(
        context,
        listen: false,
      );

      // Load choirs safely
      try {
        await choirController.loadChoirs(
          userId: user.id,
          adminView: user.isAdmin,
        );
        if (mounted) {
          await context.read<MyChoirPermissions>().load(
            user,
            choirController.choirs,
          );
        }
        if (mounted) {
          context.read<AuthController>().setRunsAChoir(
            _runsAChoir(user, choirController.choirs),
          );
        }
      } catch (e) {
        Logger.error('Error loading choirs', e);
      }

      // Staff see the figures for every choir they look after, all loaded at
      // once straight from the database. Anything that cannot be read is
      // left out rather than guessed.
      if (_hasStaffAccess(user)) {
        final choirs = choirController.choirs;
        final figures = await DashboardService().load([
          for (final c in choirs) c.id,
        ]);
        if (!mounted) return;
        setState(() {
          _totalMembers = figures.members;
          _activeChoirs = choirs.length;
          _attendancePercent = figures.attendancePercent;
          // This month's completed payments, in the currency they were paid in.
          _collections = figures.received.isEmpty
              ? formatMoney(0, 'TZS')
              : figures.received.entries
                    .map((e) => formatMoney(e.value, e.key))
                    .join(' + ');
          _upcomingEvents = figures.upcomingEvents;
          _incompleteChoirs = figures.incompleteChoirs;
          _recentActivities = figures.activities;
        });
      }

      if (!mounted) return;
      setState(() {
        _isDashboardLoading = false;
      });
    } catch (e) {
      Logger.error('Error loading dashboard data', e);
      if (!mounted) return;
      setState(() {
        _isDashboardLoading = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAccess();
  }

  /// Works out again what the person may do, without a loading state, and
  /// updates the screen only if something changed (a role, or who runs a
  /// choir).
  Future<void> _refreshAccess() async {
    if (!mounted) return;
    final auth = context.read<AuthController>();
    final choirController = context.read<ChoirController>();
    final permissions = context.read<MyChoirPermissions>();
    final user = auth.currentUser;
    if (user == null) return;
    final roleChanged = await auth.refreshRoleQuietly();
    if (!mounted) return;
    final fresh = auth.currentUser ?? user;
    final choirsChanged = await choirController.refreshChoirsQuietly(
      userId: fresh.id,
      adminView: fresh.isAdmin,
    );
    if (!mounted) return;
    // Memberships (roles, positions) are read every time: they are small, and
    // a change there is invisible in the choir list.
    await permissions.load(fresh, choirController.choirs);
    if (!mounted) return;
    if (roleChanged || choirsChanged) {
      auth.setRunsAChoir(_runsAChoir(fresh, choirController.choirs));
      setState(() {});
    }
  }

  @override
  void dispose() {
    _accessTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _notifications.stop();
    _dashboardController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthController>(
      builder: (context, authController, child) {
        final user = authController.currentUser;
        // Rebuild when the choirs load: being a choir's admin opens the tabs.
        context.watch<ChoirController>();
        context.watch<MyChoirPermissions>();

        if (user == null) {
          return const LoginScreen();
        }

        if (ResponsiveUtils.isDesktop(context)) {
          return _buildDesktopShell(user);
        }

        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: _buildAppBar(user),
          body: Container(
            decoration: const BoxDecoration(
              gradient: AppColors.backgroundGradient,
            ),
            child: SafeArea(child: _buildBody(user)),
          ),
          bottomNavigationBar: _buildBottomNav(user),
          floatingActionButton: _selectedIndex == 0 ? _buildFAB() : null,
        );
      },
    );
  }

  /// Wide-window layout: a persistent sidebar in place of the mobile bottom
  /// nav, plus a top header (search/notifications/profile) above the same
  /// tab content the mobile layout shows via [_buildBody].
  Widget _buildDesktopShell(UserModel user) {
    return Scaffold(
      body: Row(
        children: [
          AppSidebar(
            items: _navItemsFor(user),
            selectedIndex: _visibleTabs(user).indexOf(_selectedIndex),
            canAccess: (_) => true,
            onSelect: (index) =>
                setState(() => _selectedIndex = _visibleTabs(user)[index]),
          ),
          Expanded(
            child: Column(
              children: [
                AppTopHeader(
                  user: user,
                  searchHint: context.tr('dashSearchHint'),
                  onProfileTap: () => _showUserMenu(user),
                  onNotificationsTap: () => _openNotifications(user),
                  notificationCount: context
                      .watch<NotificationController>()
                      .unread,
                ),
                Expanded(
                  child: Container(
                    color: const Color(0xFFF5F8FC),
                    // Wider than other pages: the dashboard has stat cards and
                    // grids that use the space, but still stop short of the
                    // full window.
                    child: PageColumn(maxWidth: 960, child: _buildBody(user)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _selectedIndex == 0 ? _buildFAB() : null,
    );
  }

  PreferredSizeWidget _buildAppBar(UserModel user) {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      title: Text(
        _getPageTitle(context),
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: AppColors.gray800,
        ),
      ),
      actions: [
        Consumer<NotificationController>(
          builder: (context, notifications, _) => IconButton(
            tooltip: context.tr('notifications'),
            onPressed: () => _openNotifications(user),
            icon: Badge(
              isLabelVisible: notifications.unread > 0,
              label: Text('${notifications.unread}'),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.gray800,
              ),
            ),
          ),
        ),
        const LanguageSelectorButton(),
        const SizedBox(width: 8),
        Container(
          margin: const EdgeInsets.only(right: 16),
          child: GestureDetector(
            onTap: () => _showUserMenu(user),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.glassBorder),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      shape: BoxShape.circle,
                    ),
                    child: (user.profileImageUrl?.isNotEmpty == true)
                        ? ClipOval(
                            child: Image.network(
                              user.profileImageUrl!,
                              width: 32,
                              height: 32,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Center(
                                  child: Text(
                                    user.fullName.isNotEmpty
                                        ? user.fullName[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                );
                              },
                            ),
                          )
                        : Center(
                            child: Text(
                              user.fullName.isNotEmpty
                                  ? user.fullName[0].toUpperCase()
                                  : 'U',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        user.fullName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: AppColors.gray800,
                        ),
                      ),
                      Text(
                        _getRoleDisplayName(context, user.role),
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.gray500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: AppColors.gray600,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(UserModel user) {
    if (!_canAccessTab(user, _selectedIndex)) {
      return Center(
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 64,
                color: AppColors.gray400,
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('accessRestricted'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.gray700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('noPermission'),
                style: const TextStyle(color: AppColors.gray500),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    switch (_selectedIndex) {
      case 0:
        return _buildDashboard(user);
      case 1:
        return const ChoirListScreen();
      case 2:
        return const MembersListScreen();
      case 3:
        return const MusicHubScreen();
      case 4:
        return _can(user, ChoirPermission.takeAttendance)
            ? const AttendanceScreen()
            : const MyAttendanceScreen();
      case 5:
        return _can(user, ChoirPermission.managePayments)
            ? const BasicPaymentsScreen()
            : const MyContributionsScreen();
      case 7:
        return const AnnouncementsScreen();
      case 8:
        return const EventsScreen();
      case 9:
        return const ProjectsScreen();
      case 10:
        return const GovernanceScreen();
      case 11:
        return const CommunityScreen();
      case 6:
        return const ReportsScreen();
      default:
        return _buildDashboard(user);
    }
  }

  Widget _buildDashboard(UserModel user) {
    return AnimatedBuilder(
      animation: _dashboardController,
      builder: (context, child) {
        return FadeTransition(
          opacity: _fadeIn,
          child: SlideTransition(
            position: _slideIn,
            child: RefreshIndicator(
              onRefresh: _loadDashboardData,
              color: AppColors.primary,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildWelcomeCard(user),
                    JoinStatusCard(
                      hasChoir: context
                          .read<ChoirController>()
                          .choirs
                          .isNotEmpty,
                    ),
                    if (_can(user, ChoirPermission.manageProjects) ||
                        _can(user, ChoirPermission.overseeProjects)) ...[
                      const SizedBox(height: 16),
                      const ProjectsSummaryCard(),
                    ],
                    if (!_isNewMemberWithoutChoir(user)) ...[
                      const SizedBox(height: 16),
                      UpcomingEventsCard(
                        onSeeAll: () => setState(() => _selectedIndex = 8),
                      ),
                    ],
                    if (user.isAdmin) const PendingChoirRequestsCard(),
                    if (_runsAChoir(
                      user,
                      context.watch<ChoirController>().choirs,
                    ))
                      ChoirGetStartedCard(
                        choirs: [
                          for (final c
                              in context.watch<ChoirController>().choirs)
                            if (c.adminId == user.id || c.leaderId == user.id)
                              c,
                        ],
                      ),
                    if (_can(user, ChoirPermission.managePayments) &&
                        context.watch<ChoirController>().selectedChoir != null)
                      TreasurerSnapshotCard(
                        choir: context.watch<ChoirController>().selectedChoir!,
                        onRecordPayment: () =>
                            setState(() => _selectedIndex = 5),
                      ),
                    if (_can(user, ChoirPermission.approveJoinRequests))
                      PendingRequestsCard(
                        choirs: [
                          for (final choir
                              in context.watch<ChoirController>().choirs)
                            if (context.watch<MyChoirPermissions>().can(
                              ChoirPermission.approveJoinRequests,
                              choir.id,
                            ))
                              choir,
                        ],
                      ),
                    // A member who is not in a choir yet has nothing to count,
                    // so skip the numbers until a choir approves them.
                    if (_can(user, ChoirPermission.manageMembers) ||
                        _can(user, ChoirPermission.managePayments) ||
                        _can(user, ChoirPermission.takeAttendance))
                      MemberRequestsCard(
                        choirs: context.watch<ChoirController>().choirs,
                      ),
                    if (!_isNewMemberWithoutChoir(user) &&
                        !_hasStaffAccess(user)) ...[
                      // Members see their own numbers, never the choir's.
                      const SizedBox(height: 24),
                      const MemberSummaryCard(),
                      const SizedBox(height: 16),
                      const MyMembershipCard(),
                      const SizedBox(height: 16),
                      const MyRequestsCard(),
                      const SizedBox(height: 24),
                      _buildQuickActionsSection(user),
                    ] else if (!_isNewMemberWithoutChoir(user)) ...[
                      const SizedBox(height: 24),
                      _buildStatsOverview(user),
                      const SizedBox(height: 24),
                      _buildQuickActionsSection(user),
                      const SizedBox(height: 24),
                      _buildRecentActivitySection(),
                    ],
                    const SizedBox(height: 100), // Space for FAB
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  bool _isNewMemberWithoutChoir(UserModel user) =>
      !_isDashboardLoading &&
      user.role == UserRole.choirMember &&
      context.read<ChoirController>().choirs.isEmpty;

  Widget _buildWelcomeCard(UserModel user) {
    return GlassCard(
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: (user.profileImageUrl?.isNotEmpty == true)
                ? ClipOval(
                    child: Image.network(
                      user.profileImageUrl!,
                      width: 60,
                      height: 60,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Center(
                          child: Text(
                            user.fullName.isNotEmpty
                                ? user.fullName[0].toUpperCase()
                                : 'U',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 24,
                            ),
                          ),
                        );
                      },
                    ),
                  )
                : Center(
                    child: Text(
                      user.fullName.isNotEmpty
                          ? user.fullName[0].toUpperCase()
                          : 'U',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 24,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('welcomeBackName'),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.gray500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  user.fullName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.gray800,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _getRoleDisplayName(context, user.role),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openNotifications(user),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Badge(
                isLabelVisible:
                    context.watch<NotificationController>().unread > 0,
                label: Text(
                  '${context.watch<NotificationController>().unread}',
                ),
                child: const Icon(
                  Icons.notifications_rounded,
                  color: AppColors.secondary,
                  size: 24,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsOverview(UserModel user) {
    if (_isDashboardLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('overview'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('overview'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.gray800,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AnimatedStatCard(
                title: context.tr('totalMembers'),
                value: _totalMembers.toString(),
                icon: Icons.people_rounded,
                iconColor: AppColors.primary,
                subtitle: _totalMembers > 0
                    ? context.tr('active')
                    : context.tr('noMembers'),
                onTap: () => setState(() => _selectedIndex = 2),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AnimatedStatCard(
                title: context.tr('activeChoirs'),
                value: _activeChoirs.toString(),
                icon: Icons.music_note_rounded,
                iconColor: AppColors.secondary,
                subtitle: _activeChoirs > 0
                    ? context.tr('managing')
                    : context.tr('noChoirs'),
                onTap: () => setState(() => _selectedIndex = 1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AnimatedStatCard(
                title: context.tr('attendance'),
                value: _attendancePercent == null
                    ? '—'
                    : '${_attendancePercent!.toStringAsFixed(0)}%',
                icon: Icons.check_circle_rounded,
                iconColor: _attendancePercent == null
                    ? AppColors.gray400
                    : _attendancePercent! >= 75
                    ? AppColors.success
                    : _attendancePercent! >= 50
                    ? AppColors.warning
                    : AppColors.error,
                subtitle: context.tr('dashLast30Days'),
                onTap: () => setState(() => _selectedIndex = 4),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AnimatedStatCard(
                title: context.tr('collections'),
                value: _collections ?? '—',
                icon: Icons.payment_rounded,
                iconColor: AppColors.warning,
                subtitle: context.tr('thisMonth'),
                onTap: () => setState(() => _selectedIndex = 5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AnimatedStatCard(
                title: context.tr('dashEvents'),
                value: _upcomingEvents == null ? '—' : '$_upcomingEvents',
                icon: Icons.event_rounded,
                iconColor: AppColors.warning,
                subtitle: context.tr('dashUpcoming'),
                onTap: () {
                  if (_canAccessTab(user, 8)) {
                    setState(() => _selectedIndex = 8);
                  }
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AnimatedStatCard(
                title: context.tr('notifications'),
                value: '${context.watch<NotificationController>().unread}',
                icon: Icons.notifications_rounded,
                iconColor: AppColors.secondary,
                subtitle: context.tr('dashUnread'),
                onTap: () => _openNotifications(user),
              ),
            ),
          ],
        ),
        if (_incompleteChoirs > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 16,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr('dashSomeNotLoaded'),
                    style: const TextStyle(
                      color: AppColors.gray600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildQuickActionsSection(UserModel user) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('quickActions'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.gray800,
          ),
        ),
        const SizedBox(height: 16),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          // A fixed height, so a label that wraps to two lines (or larger
          // text) still fits instead of overflowing the card.
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 150,
          ),
          children: _getQuickActions(user),
        ),
      ],
    );
  }

  Widget _buildRecentActivitySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('recentActivity'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.gray800,
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          child: _isDashboardLoading
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
                    ),
                  ),
                )
              : _recentActivities.isEmpty
              ? Column(
                  children: [
                    const Icon(
                      Icons.timeline_rounded,
                      size: 48,
                      color: AppColors.gray400,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      context.tr('noRecentActivity'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.gray600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr('activityWillAppear'),
                      style: const TextStyle(
                        color: AppColors.gray500,
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                )
              : Column(
                  children: _recentActivities
                      .take(5)
                      .map((activity) => _buildActivityItem(activity))
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildActivityItem(ActivityModel activity) {
    IconData icon;
    Color iconColor;

    switch (activity.type) {
      case ActivityType.memberJoined:
        icon = Icons.person_add_rounded;
        iconColor = AppColors.primary;
        break;
      case ActivityType.attendanceRecorded:
        icon = Icons.check_circle_rounded;
        iconColor = AppColors.success;
        break;
      case ActivityType.paymentReceived:
        icon = Icons.payment_rounded;
        iconColor = AppColors.warning;
        break;
      case ActivityType.choirUpdated:
        icon = Icons.music_note_rounded;
        iconColor = AppColors.secondary;
        break;
      case ActivityType.eventCreated:
        icon = Icons.event_rounded;
        iconColor = AppColors.accent;
        break;
      default:
        icon = Icons.info_rounded;
        iconColor = AppColors.gray500;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity.title.startsWith('dashAct_')
                      ? context.tr(activity.title)
                      : activity.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.gray800,
                  ),
                ),
                if (activity.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    activity.description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.gray500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          Text(
            _formatActivityTime(activity.timestamp),
            style: const TextStyle(fontSize: 12, color: AppColors.gray400),
          ),
        ],
      ),
    );
  }

  String _formatActivityTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}${context.tr('dashDaysAgoSuffix')}';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}${context.tr('dashHoursAgoSuffix')}';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}${context.tr('dashMinutesAgoSuffix')}';
    } else {
      return context.tr('dashJustNow');
    }
  }

  /// The phone bar shows at most five places. With more than that, the last
  /// slot is "More", which opens the rest in a sheet.
  static const int _bottomSlots = 5;

  void _showMoreSheet(UserModel user, int firstHidden) {
    final tabs = _bottomNavTabs(user);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var i = firstHidden; i < tabs.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    setState(() => _selectedIndex = tabs[i]);
                  },
                  child: Container(
                    width: 96,
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tabs[i] == _selectedIndex
                          ? _navItemForIndex(
                              user,
                              tabs[i],
                            ).color.withValues(alpha: 0.12)
                          : AppColors.gray100,
                      borderRadius: BorderRadius.circular(16),
                      border: tabs[i] == _selectedIndex
                          ? Border.all(
                              color: _navItemForIndex(user, tabs[i]).color,
                            )
                          : null,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          _navItemForIndex(user, tabs[i]).icon,
                          color: _navItemForIndex(user, tabs[i]).color,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _navItemForIndex(user, tabs[i]).label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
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

  Widget _buildBottomNav(UserModel user) {
    final tabs = _bottomNavTabs(user);
    final overflow = tabs.length > _bottomSlots;
    final shownCount = overflow ? _bottomSlots - 1 : tabs.length;
    final position = tabs.indexOf(_selectedIndex);
    final inMore = overflow && position >= shownCount;
    final current = inMore ? shownCount : (position < 0 ? 0 : position);

    BottomNavigationBarItem entry(
      IconData icon,
      String label,
      Color color,
      bool selected,
    ) {
      return BottomNavigationBarItem(
        icon: Container(
          padding: const EdgeInsets.all(8),
          decoration: selected
              ? BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                )
              : null,
          child: Icon(icon, color: color),
        ),
        label: label,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowMedium,
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          currentIndex: current,
          onTap: (index) {
            if (overflow && index == shownCount) {
              _showMoreSheet(user, shownCount);
            } else {
              setState(() => _selectedIndex = tabs[index]);
            }
          },
          backgroundColor: Colors.transparent,
          elevation: 0,
          selectedItemColor: AppColors.gray800,
          unselectedItemColor: AppColors.gray400,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
          items: [
            for (var i = 0; i < shownCount; i++)
              entry(
                _navItemForIndex(user, tabs[i]).icon,
                _navItemForIndex(user, tabs[i]).label,
                _navItemForIndex(user, tabs[i]).color,
                tabs[i] == _selectedIndex,
              ),
            if (overflow)
              entry(
                Icons.apps_rounded,
                context.tr('navMore'),
                AppColors.gray600,
                inMore,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFAB() {
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.4),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FloatingActionButton(
        onPressed: () => _showQuickActionModal(),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
      ),
    );
  }

  List<Widget> _getQuickActions(UserModel user) {
    final List<QuickAction> actions = [];

    final staffActions = <QuickAction>[
      if (_can(user, ChoirPermission.manageMembers))
        QuickAction(
          icon: Icons.person_add_rounded,
          title: context.tr('addMember'),
          gradient: AppColors.primaryGradient,
          onTap: () => _showAddMemberOptions(),
        ),
      if (_can(user, ChoirPermission.takeAttendance))
        QuickAction(
          icon: Icons.check_circle_rounded,
          title: context.tr('takeAttendance'),
          gradient: AppColors.secondaryGradient,
          onTap: () => setState(() => _selectedIndex = 4),
        ),
      if (_can(user, ChoirPermission.managePayments))
        QuickAction(
          icon: Icons.payment_rounded,
          title: context.tr('recordPayment'),
          gradient: const LinearGradient(
            colors: [AppColors.warning, AppColors.accent],
          ),
          onTap: () => setState(() => _selectedIndex = 5),
        ),
      if (_can(user, ChoirPermission.sendMessages))
        QuickAction(
          icon: Icons.message_rounded,
          title: context.tr('dashSendMessage'),
          gradient: const LinearGradient(
            colors: [AppColors.info, AppColors.primary],
          ),
          onTap: () => _showMessagingOptions(user),
        ),
      if (_can(user, ChoirPermission.viewReports))
        QuickAction(
          icon: Icons.analytics_rounded,
          title: context.tr('viewReports'),
          gradient: const LinearGradient(
            colors: [Color(0xFF8B5CF6), Color(0xFFA855F7)],
          ),
          onTap: () => setState(() => _selectedIndex = 6),
        ),
    ];
    if (staffActions.isNotEmpty) {
      actions.addAll(staffActions);
    } else {
      actions.addAll([
        QuickAction(
          icon: Icons.person_rounded,
          title: context.tr('myProfile'),
          gradient: AppColors.primaryGradient,
          onTap: () => _showProfile(),
        ),
        QuickAction(
          icon: Icons.history_rounded,
          title: context.tr('myAttendance'),
          gradient: AppColors.secondaryGradient,
          onTap: () => setState(() => _selectedIndex = 4),
        ),
        QuickAction(
          icon: Icons.receipt_rounded,
          title: context.tr('paymentHistory'),
          gradient: const LinearGradient(
            colors: [AppColors.warning, AppColors.accent],
          ),
          onTap: () => setState(() => _selectedIndex = 5),
        ),
        QuickAction(
          icon: Icons.notifications_rounded,
          title: context.tr('notifications'),
          gradient: const LinearGradient(
            colors: [Color(0xFF8B5CF6), Color(0xFFA855F7)],
          ),
          onTap: () => _openNotifications(user),
        ),
      ]);
    }

    return actions.map((action) => _buildQuickActionCard(action)).toList();
  }

  Widget _buildQuickActionCard(QuickAction action) {
    return GlassCard(
      onTap: action.onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: action.gradient,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowLight,
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(action.icon, size: 24, color: Colors.white),
          ),
          const SizedBox(height: 12),
          Text(
            action.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.gray700,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// Whether this person is the admin or leader of at least one choir.
  bool _runsAChoir(UserModel user, List<ChoirModel> choirs) =>
      choirs.any((c) => c.adminId == user.id || c.leaderId == user.id);

  /// Admins and account-level leaders, plus anyone who has been made the
  /// admin or leader of a choir (for example from the member roles).
  bool _hasStaffAccess(UserModel user) =>
      user.isAdmin ||
      user.role == UserRole.choirLeader ||
      context.read<MyChoirPermissions>().hasAnyStaffRight ||
      _runsAChoir(user, context.read<ChoirController>().choirs);

  /// Whether [user] may do [permission] in at least one choir. Admins and
  /// account-level leaders may do everything.
  bool _can(UserModel user, ChoirPermission permission) =>
      user.isAdmin ||
      user.role == UserRole.choirLeader ||
      context.read<MyChoirPermissions>().canAnywhere(permission);

  bool _canAccessTab(UserModel user, int tabIndex) {
    switch (tabIndex) {
      case 0: // Dashboard
        return true;
      case 1: // Choirs: where join requests are handled
        return _can(user, ChoirPermission.approveJoinRequests) ||
            _can(user, ChoirPermission.manageMembers);
      case 2: // Members
        return _can(user, ChoirPermission.manageMembers);
      case 3: // Music
        return true; // Music is accessible to all users
      case 4: // Attendance
        return true;
      case 5: // Payments
        return true;
      case 6: // Reports
        return _can(user, ChoirPermission.viewReports);
      case 7: // Announcements, for people who do not send messages themselves
        return !_can(user, ChoirPermission.sendMessages);
      case 8: // Events: anyone who belongs to a choir
        return context.read<ChoirController>().choirs.isNotEmpty;
      case 9: // Projects: members see the public ones
        return context.read<ChoirController>().choirs.isNotEmpty;
      case 10: // Governance: the board and the officers who serve it
        return _can(user, ChoirPermission.manageGovernance);
      case 11: // Community: directory, gallery and certificates
        return context.read<ChoirController>().choirs.isNotEmpty;
      default:
        return false;
    }
  }

  String _getPageTitle(BuildContext context) {
    switch (_selectedIndex) {
      case 0:
        return context.tr('dashboard');
      case 1:
        return context.tr('choirs');
      case 2:
        return context.tr('members');
      case 3:
        return context.tr('dashMusic');
      case 4:
        return context.tr('attendance');
      case 5:
        return context.tr('payments');
      case 6:
        return context.tr('reports');
      case 7:
        return context.tr('portalAnnouncements');
      case 8:
        return context.tr('evEvents');
      case 9:
        return context.tr('pjProjects');
      case 10:
        return context.tr('gvGovernance');
      case 11:
        return context.tr('cmCommunity');
      default:
        return context.tr('appName');
    }
  }

  String _getRoleDisplayName(BuildContext context, UserRole role) {
    switch (role) {
      case UserRole.superAdmin:
        return context.tr('superAdministrator');
      case UserRole.admin:
        return context.tr('administrator');
      case UserRole.choirLeader:
        return context.tr('choirLeader');
      case UserRole.choirMember:
        return context.tr('choirMember');
    }
  }

  void _showUserMenu(UserModel user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => CustomBottomSheet(
        title: context.tr('accountMenu'),
        child: Column(
          children: [
            ListTile(
              leading: const Icon(
                Icons.person_rounded,
                color: AppColors.primary,
              ),
              title: Text(context.tr('profile')),
              onTap: () {
                Navigator.pop(context);
                _showProfile();
              },
            ),
            if (user.isAdmin)
              ListTile(
                leading: const Icon(
                  Icons.church_rounded,
                  color: AppColors.warning,
                ),
                title: Text(context.tr('crQueueTitle')),
                onTap: () {
                  Navigator.pop(context);
                  Get.to(() => const ChoirRequestsScreen());
                },
              ),
            if (user.role == UserRole.superAdmin)
              ListTile(
                leading: const Icon(
                  Icons.manage_accounts_rounded,
                  color: AppColors.primary,
                ),
                title: Text(context.tr('arTitle')),
                onTap: () {
                  Navigator.pop(context);
                  Get.to(() => const AccountRolesScreen());
                },
              ),
            ListTile(
              leading: const Icon(
                Icons.settings_rounded,
                color: AppColors.gray600,
              ),
              title: Text(context.tr('settings')),
              onTap: () {
                Navigator.pop(context);
                _showSettings();
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.error),
              title: Text(
                context.tr('logout'),
                style: const TextStyle(color: AppColors.error),
              ),
              onTap: () {
                Navigator.pop(context);
                _logout();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickActionModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => CustomBottomSheet(
        title: context.tr('quickActions'),
        child: Consumer<AuthController>(
          builder: (context, authController, child) {
            final user = authController.currentUser;
            if (user == null) return const SizedBox();

            final quickActionWidgets = _getQuickActions(user);

            return GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              // A fixed height, so a label that wraps to two lines (or larger
              // text) still fits instead of overflowing the card.
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                mainAxisExtent: 150,
              ),
              children: quickActionWidgets,
            );
          },
        ),
      ),
    );
  }

  void _showProfile() {
    final authController = Provider.of<AuthController>(context, listen: false);
    if (authController.currentUser != null) {
      Get.to(() => EditProfileScreen(user: authController.currentUser));
    }
  }

  /// Opens the notifications; tapping one can send the person to the tab it
  /// is about.
  Future<void> _openNotifications(UserModel user) async {
    final tab = await Navigator.of(
      context,
    ).push<int>(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    if (tab != null && mounted && _visibleTabs(user).contains(tab)) {
      setState(() => _selectedIndex = tab);
    }
  }

  void _showSettings() {
    Get.to(() => const SettingsScreen());
  }

  void _logout() async {
    final authController = Provider.of<AuthController>(context, listen: false);
    await authController.signOut();
    Get.offAll(() => const LoginScreen());
  }

  void _showAddMemberOptions() async {
    // First get available choirs
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );
    final choirs = choirController.choirs;

    if (choirs.isEmpty) {
      Get.snackbar(
        context.tr('dashNoChoirsTitle'),
        context.tr('dashNoChoirsMessage'),
        backgroundColor: Colors.orange,
        colorText: Colors.white,
      );
      return;
    }

    if (choirs.length == 1) {
      // If only one choir, go directly to add member
      final choir = choirs.first;
      Get.to(() => AddMemberScreen(choirId: choir.id, choirName: choir.name));
    } else {
      // Show choir selection dialog
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.tr('dashSelectChoir')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: choirs
                .map(
                  (choir) => ListTile(
                    title: Text(choir.name),
                    subtitle: Text(
                      '${choir.memberCount} ${context.tr('members')}',
                    ),
                    leading: const Icon(Icons.music_note),
                    onTap: () {
                      Navigator.pop(context);
                      Get.to(
                        () => AddMemberScreen(
                          choirId: choir.id,
                          choirName: choir.name,
                        ),
                      );
                    },
                  ),
                )
                .toList(),
          ),
        ),
      );
    }
  }

  void _showMessagingOptions(UserModel user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => CustomBottomSheet(
        title: context.tr('dashCommunication'),
        child: Column(
          children: [
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.message, color: AppColors.primary),
              ),
              title: Text(context.tr('dashSendMessage')),
              subtitle: Text(context.tr('dashSendMessageSubtitle')),
              onTap: () {
                Navigator.pop(context);
                Get.to(() => const ComposeMessageScreen());
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.announcement, color: AppColors.info),
              ),
              title: Text(context.tr('dashSendAnnouncement')),
              subtitle: Text(context.tr('dashSendAnnouncementSubtitle')),
              onTap: () {
                Navigator.pop(context);
                Get.to(
                  () => ComposeMessageScreen(
                    subject: context.tr('dashImportantAnnouncementSubject'),
                  ),
                );
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.schedule, color: AppColors.warning),
              ),
              title: Text(context.tr('dashSendReminder')),
              subtitle: Text(context.tr('dashSendReminderSubtitle')),
              onTap: () {
                Navigator.pop(context);
                Get.to(
                  () => ComposeMessageScreen(
                    subject: context.tr('dashReminderUpcomingEventSubject'),
                  ),
                );
              },
            ),
            if (_hasStaffAccess(user)) ...[
              const Divider(),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.inbox, color: AppColors.success),
                ),
                title: Text(context.tr('dashViewAllMessages')),
                subtitle: Text(context.tr('dashViewAllMessagesSubtitle')),
                onTap: () {
                  Navigator.pop(context);
                  Get.to(() => const MessagesListScreen());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NavItem {
  NavItem({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;
}

class QuickAction {
  QuickAction({
    required this.icon,
    required this.title,
    required this.gradient,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final Gradient gradient;
  final VoidCallback onTap;
}
