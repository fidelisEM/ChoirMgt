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
import '../../utils/dashboard_access.dart';
import '../../widgets/dashboard/dash_header.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'global_search_screen.dart';
import '../../widgets/dashboard/dash_panels.dart';
import '../../widgets/dashboard/executive_dashboard.dart';
import '../../services/event_service.dart';
import '../events/event_detail_screen.dart';
import '../events/event_form_screen.dart';
import '../music/add_music_screen.dart';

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

  // Dashboard figures. Each is a value, unavailable (shown as "—", never a
  // guess) or hidden from this person; see [Figure].
  DashboardFigures _figures = const DashboardFigures.empty();

  /// What this person may see across all their choirs, and how many choirs
  /// the figures cover.
  ChoirAccess _access = const ChoirAccess();
  int _scopeChoirs = 0;

  /// The platform as a whole; only loaded for the Super Admin.
  PlatformFigures? _platform;

  /// The latest announcements, for people without a staff role.
  Figure<List<AnnouncementBrief>> _announcements = const Figure.hidden();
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
      color: AppColors.readable(Colors.amber.shade800),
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
      color: AppColors.readable(Colors.lightGreen.shade700),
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

      // Staff see the figures of the choirs they look after, and of each
      // only what they may see there. Everything is read at once, straight
      // from the database; what cannot be read is shown as unavailable.
      if (_hasStaffAccess(user)) {
        final permissions = context.read<MyChoirPermissions>();
        final scopes = <ChoirScope>[
          for (final c in choirController.choirs)
            ChoirScope(
              c.id,
              ChoirAccess.from({
                for (final p in ChoirPermission.values)
                  if (permissions.can(p, c.id)) p,
              }),
            ),
        ].where((scope) => scope.access.any).toList();
        final figures = await DashboardService().load(scopes);
        if (user.role == UserRole.superAdmin) {
          final platform = await DashboardService().loadPlatform();
          if (!mounted) return;
          setState(() => _platform = platform);
        }
        if (!mounted) return;
        setState(() {
          _figures = figures;
          _scopeChoirs = scopes.length;
          _access = ChoirAccess(
            members: scopes.any((x) => x.access.members),
            attendance: scopes.any((x) => x.access.attendance),
            finance: scopes.any((x) => x.access.finance),
            events: scopes.any((x) => x.access.events),
          );
        });
      }

      if (!_hasStaffAccess(user) && choirController.choirs.isNotEmpty) {
        final announcements = await DashboardService().announcements([
          for (final c in choirController.choirs) c.id,
        ]);
        if (!mounted) return;
        setState(() => _announcements = announcements);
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
            decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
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
  /// Opens the search page with what was typed in the header. Choosing a
  /// result switches to the part of the app it belongs to.
  void _openSearch(UserModel user, String query) {
    final tabs = _visibleTabs(user).toSet();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GlobalSearchScreen(
          initialQuery: query,
          allowedTabs: tabs,
          onOpenTab: (tab) {
            if (mounted && tabs.contains(tab)) {
              setState(() => _selectedIndex = tab);
            }
          },
        ),
      ),
    );
  }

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
                  onSearchSubmitted: (q) => _openSearch(user, q),
                  onProfileTap: () => _showUserMenu(user),
                  onNotificationsTap: () => _openNotifications(user),
                  notificationCount: context
                      .watch<NotificationController>()
                      .unread,
                ),
                Expanded(
                  child: Container(
                    color: _selectedIndex == 0 ? Dash.paper : Dash.paper,
                    // Wider than other pages: the dashboard has stat cards and
                    // grids that use the space, but still stop short of the
                    // full window.
                    child: PageColumn(
                      maxWidth: _selectedIndex == 0 ? 1180 : 960,
                      child: _buildBody(user),
                    ),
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
        style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.gray800),
      ),
      actions: [
        IconButton(
          tooltip: context.tr('gsSearch'),
          onPressed: () => _openSearch(user, ''),
          icon: Icon(Icons.search_rounded, color: AppColors.gray800),
        ),
        Consumer<NotificationController>(
          builder: (context, notifications, _) => IconButton(
            tooltip: context.tr('notifications'),
            onPressed: () => _openNotifications(user),
            icon: Badge(
              isLabelVisible: notifications.unread > 0,
              label: Text('${notifications.unread}'),
              child: Icon(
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
                color: AppColors.surface.withValues(alpha: 0.9),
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
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: AppColors.gray800,
                        ),
                      ),
                      Text(
                        _getRoleDisplayName(context, user.role),
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.gray500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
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
              Icon(Icons.lock_rounded, size: 64, color: AppColors.gray400),
              const SizedBox(height: 16),
              Text(
                context.tr('accessRestricted'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.gray700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('noPermission'),
                style: TextStyle(color: AppColors.gray500),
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
              color: Dash.navyLight,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: _buildDashboardContent(user),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDashboardContent(UserModel user) {
    final choirController = context.watch<ChoirController>();
    final choirs = choirController.choirs;
    final shown =
        choirController.selectedChoir ?? (choirs.isEmpty ? null : choirs.first);
    final permissions = context.watch<MyChoirPermissions>();
    final unread = context.watch<NotificationController>().unread;
    final joinStatus = JoinStatusCard(hasChoir: choirs.isNotEmpty);

    // Things waiting on this person; each card shows nothing when there is
    // nothing to do.
    final attention = <Widget>[
      if (_can(user, ChoirPermission.manageProjects) ||
          _can(user, ChoirPermission.overseeProjects)) ...[
        const ProjectsSummaryCard(),
      ],
      if (user.isAdmin) const PendingChoirRequestsCard(),
      if (_runsAChoir(user, choirs))
        ChoirGetStartedCard(
          choirs: [
            for (final c in choirs)
              if (c.adminId == user.id || c.leaderId == user.id) c,
          ],
        ),
      if (_can(user, ChoirPermission.managePayments) && shown != null)
        TreasurerSnapshotCard(
          choir: shown,
          onRecordPayment: () => setState(() => _selectedIndex = 5),
        ),
      if (_can(user, ChoirPermission.approveJoinRequests))
        PendingRequestsCard(
          choirs: [
            for (final choir in choirs)
              if (permissions.can(
                ChoirPermission.approveJoinRequests,
                choir.id,
              ))
                choir,
          ],
        ),
      if (_can(user, ChoirPermission.manageMembers) ||
          _can(user, ChoirPermission.managePayments) ||
          _can(user, ChoirPermission.takeAttendance))
        MemberRequestsCard(choirs: choirs),
    ];

    final header = (
      name: user.fullName,
      role: _getRoleDisplayName(context, user.role),
    );

    // Staff: the executive dashboard.
    if (!_isNewMemberWithoutChoir(user) && _hasStaffAccess(user)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExecutiveDashboard(
            name: header.name,
            roleLabel: header.role,
            now: DateTime.now(),
            photoUrl: user.profileImageUrl,
            choirName: shown?.name,
            choirImageUrl: shown?.imageUrl,
            unread: unread,
            access: _access,
            figures: _figures,
            loading: _isDashboardLoading,
            top: [joinStatus],
            actions: _dashActions(user),
            attention: attention,
            onNotifications: () => _openNotifications(user),
            onAccount: () => _showUserMenu(user),
            onRetry: _loadDashboardData,
            onOpenMembers: () => setState(() => _selectedIndex = 2),
            onOpenAttendance: () => setState(() => _selectedIndex = 4),
            onOpenPayments: () => setState(() => _selectedIndex = 5),
            onOpenEvents: () => setState(() => _selectedIndex = 8),
            onOpenEvent: _openEvent,
            onOpenReports: _can(user, ChoirPermission.viewReports)
                ? () => setState(() => _selectedIndex = 6)
                : null,
            onCreateEvent: _canCreateEvents(user) ? _createEvent : null,
            onApprove: _access.requests
                ? () => setState(() => _selectedIndex = 1)
                : null,
            platform: user.role == UserRole.superAdmin ? _platform : null,
            onOpenChoirs: () => setState(() => _selectedIndex = 1),
            onOpenChoirRequests: () =>
                Get.to(() => const ChoirRequestsScreen()),
            onOpenAccounts: () => Get.to(() => const AccountRolesScreen()),
          ),
          DashScopeNote(choirs: _scopeChoirs),
          const SizedBox(height: 100), // Space for the button
        ],
      );
    }

    // Members, and people who have not joined a choir yet.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashHeader(
          name: header.name,
          roleLabel: header.role,
          date: DateTime.now(),
          photoUrl: user.profileImageUrl,
          choirName: shown?.name,
          choirImageUrl: shown?.imageUrl,
          unread: unread,
          onNotifications: () => _openNotifications(user),
          onAccount: () => _showUserMenu(user),
        ),
        const SizedBox(height: 16),
        joinStatus,
        if (!_isNewMemberWithoutChoir(user)) ...[
          const SizedBox(height: 16),
          UpcomingEventsCard(
            onSeeAll: () => setState(() => _selectedIndex = 8),
          ),
        ],
        ...attention,
        if (!_isNewMemberWithoutChoir(user)) ...[
          // Members see their own numbers, never the choir's.
          const SizedBox(height: 24),
          const MemberSummaryCard(),
          const SizedBox(height: 16),
          const MyMembershipCard(),
          const SizedBox(height: 16),
          const MyRequestsCard(),
          const SizedBox(height: 16),
          DashAnnouncementsPanel(
            announcements: _announcements,
            loading: _isDashboardLoading,
            onOpen: () => setState(() => _selectedIndex = 7),
            onRetry: _loadDashboardData,
          ),
          const SizedBox(height: 20),
          DashQuickActions(actions: _memberActions(user)),
        ],
        const SizedBox(height: 100), // Space for the button
      ],
    );
  }

  /// The shortcuts this person may use, from what they may do anywhere.
  List<DashActionItem> _dashActions(UserModel user) {
    final may = {
      for (final p in ChoirPermission.values)
        if (_can(user, p)) p,
    };
    return [
      for (final action in dashActionsFor(may))
        switch (action) {
          DashAction.registerMember => DashActionItem(
            icon: Icons.person_add_alt_1_rounded,
            label: context.tr('addMember'),
            onTap: _showAddMemberOptions,
          ),
          DashAction.manageMembers => DashActionItem(
            icon: Icons.groups_rounded,
            label: context.tr('dashActManageMembers'),
            onTap: () => setState(() => _selectedIndex = 2),
          ),
          DashAction.approveJoinRequests => DashActionItem(
            icon: Icons.how_to_reg_rounded,
            label: context.tr('dashActApprove'),
            onTap: () => setState(() => _selectedIndex = 1),
          ),
          DashAction.takeAttendance => DashActionItem(
            icon: Icons.fact_check_rounded,
            label: context.tr('takeAttendance'),
            onTap: () => setState(() => _selectedIndex = 4),
          ),
          DashAction.recordPayment => DashActionItem(
            icon: Icons.payments_rounded,
            label: context.tr('recordPayment'),
            onTap: () => setState(() => _selectedIndex = 5),
          ),
          DashAction.createEvent => DashActionItem(
            icon: Icons.event_available_rounded,
            label: context.tr('dashActCreateEvent'),
            onTap: _createEvent,
          ),
          DashAction.addSong => DashActionItem(
            icon: Icons.library_music_rounded,
            label: context.tr('dashActAddSong'),
            onTap: () => Get.to(() => const AddMusicScreen()),
          ),
          DashAction.viewReports => DashActionItem(
            icon: Icons.analytics_rounded,
            label: context.tr('viewReports'),
            onTap: () => setState(() => _selectedIndex = 6),
          ),
        },
    ];
  }

  /// What a person with no staff role can open: their own records and the
  /// choir's shared places.
  List<DashActionItem> _memberActions(UserModel user) => [
    DashActionItem(
      icon: Icons.fact_check_rounded,
      label: context.tr('portalMyAttendance'),
      onTap: () => setState(() => _selectedIndex = 4),
    ),
    DashActionItem(
      icon: Icons.payments_rounded,
      label: context.tr('portalMyContributions'),
      onTap: () => setState(() => _selectedIndex = 5),
    ),
    DashActionItem(
      icon: Icons.library_music_rounded,
      label: context.tr('dashMusic'),
      onTap: () => setState(() => _selectedIndex = 3),
    ),
    DashActionItem(
      icon: Icons.campaign_rounded,
      label: context.tr('portalAnnouncements'),
      onTap: () => setState(() => _selectedIndex = 7),
    ),
    if (_canAccessTab(user, 8))
      DashActionItem(
        icon: Icons.event_rounded,
        label: context.tr('evEvents'),
        onTap: () => setState(() => _selectedIndex = 8),
      ),
    DashActionItem(
      icon: Icons.person_rounded,
      label: context.tr('myProfile'),
      onTap: _showProfile,
    ),
  ];

  bool _canCreateEvents(UserModel user) =>
      _can(user, ChoirPermission.manageEvents) ||
      _can(user, ChoirPermission.manageCommitteeEvents) ||
      _can(user, ChoirPermission.manageRehearsals);

  /// Opens the new-event form for the choir shown in the header.
  Future<void> _createEvent() async {
    final choirController = context.read<ChoirController>();
    final choir =
        choirController.selectedChoir ??
        (choirController.choirs.isEmpty ? null : choirController.choirs.first);
    if (choir == null) return;
    final categories = await EventService().categories(choir.id);
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            EventFormScreen(choirId: choir.id, categories: categories),
      ),
    );
    if (saved == true && mounted) await _loadDashboardData();
  }

  void _openEvent(EventBrief brief) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EventDetailScreen(event: EventModel.fromJson(brief.row)),
      ),
    );
  }

  bool _isNewMemberWithoutChoir(UserModel user) =>
      !_isDashboardLoading &&
      user.role == UserRole.choirMember &&
      context.read<ChoirController>().choirs.isEmpty;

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
        color: AppColors.surface.withValues(alpha: 0.9),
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
            style: TextStyle(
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
              leading: Icon(Icons.settings_rounded, color: AppColors.gray600),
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
