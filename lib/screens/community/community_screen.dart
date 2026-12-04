import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../services/community_feed_service.dart';
import '../../services/member_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/page_column.dart';
import 'certificates_tab.dart';
import 'cm_announcements_tab.dart';
import 'cm_common.dart';
import 'cm_feed_list.dart';
import 'cm_groups_tab.dart';
import 'cm_guidelines_tab.dart';
import 'cm_insights_tab.dart';
import 'cm_moderation_tab.dart';
import 'directory_tab.dart';
import 'gallery_tab.dart';

/// The choir community: a feed of posts with reactions and comments, official
/// announcements, a prayer and welfare space, small groups, the member
/// directory, the gallery, certificates, the guidelines, and for the people
/// who look after it, moderation and activity totals.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({
    super.key,
    this.service,
    this.testChoirId,
    this.testUserId,
    this.testLeader,
    this.testModerator,
    this.testMembers,
  });

  final CommunityFeedService? service;

  /// Used by tests to skip the controllers.
  final String? testChoirId;
  final String? testUserId;
  final bool? testLeader;
  final bool? testModerator;
  final List<CmMember>? testMembers;

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with TickerProviderStateMixin {
  late final CommunityFeedService _service =
      widget.service ?? CommunityFeedService();
  CmCtx? _ctx;
  List<Announcement> _pinned = [];
  String? _loadedChoir;
  bool _loading = true;
  TabController? _tabs;
  int _tabCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  String? get _choirId {
    if (widget.testChoirId != null) return widget.testChoirId;
    final choirs = context.read<ChoirController>();
    return choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
  }

  Future<void> _load() async {
    final id = _choirId;
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    final me =
        widget.testUserId ??
        context.read<AuthController>().currentUser?.id ??
        '';
    final myName = widget.testUserId != null
        ? 'Me'
        : context.read<AuthController>().currentUser?.fullName ?? '';
    final perms = widget.testLeader == null
        ? context.read<MyChoirPermissions>()
        : null;
    final leader =
        widget.testLeader ??
        (perms!.can(ChoirPermission.sendMessages, id) ||
            perms.can(ChoirPermission.manageGovernance, id));
    final moderator =
        widget.testModerator ??
        (perms!.can(ChoirPermission.manageMembers, id) ||
            perms.can(ChoirPermission.manageGovernance, id));

    List<CmMember> members = widget.testMembers ?? [];
    if (widget.testMembers == null) {
      final rows = await MemberService().getChoirMembersWithUserInfo(id);
      members = [
        for (final m in rows)
          if (((m['user_id'] ?? '') as String).isNotEmpty &&
              '${m['status']}' == 'active')
            CmMember(
              userId: m['user_id'] as String,
              name:
                  (((m['users'] as Map?)?['full_name'] ?? '') as String).isEmpty
                  ? (((m['users'] as Map?)?['email'] ?? '') as String)
                  : ((m['users'] as Map)['full_name'] as String),
            ),
      ];
    }
    final groups = await _service.groups(id);
    List<Announcement> pinned = [];
    try {
      final a = await _service.announcements(id, size: 5);
      pinned = a.rows.where((x) => x.pinned).take(2).toList();
    } catch (_) {}
    if (!mounted) return;
    final tabCount = 7 + 1 + (moderator ? 1 : 0) + (leader ? 1 : 0);
    if (_tabs == null || _tabCount != tabCount) {
      _tabs?.dispose();
      _tabs = TabController(length: tabCount, vsync: this);
      _tabCount = tabCount;
    }
    setState(() {
      _loadedChoir = id;
      _pinned = pinned;
      _ctx = CmCtx(
        choirId: id,
        me: me,
        myName: myName,
        leader: leader,
        moderator: moderator,
        service: _service,
        members: members,
        groups: groups,
        reload: _reloadGroups,
      );
      _loading = false;
    });
  }

  Future<void> _reloadGroups() async {
    final c = _ctx;
    if (c == null) return;
    final g = await _service.groups(c.choirId);
    if (!mounted) return;
    setState(() {
      _ctx = CmCtx(
        choirId: c.choirId,
        me: c.me,
        myName: c.myName,
        leader: c.leader,
        moderator: c.moderator,
        service: c.service,
        members: c.members,
        groups: g,
        reload: _reloadGroups,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.testChoirId == null) {
      final selected = context.watch<ChoirController>().selectedChoir?.id;
      if (!_loading &&
          selected != null &&
          _loadedChoir != null &&
          selected != _loadedChoir) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && selected != _loadedChoir) {
            setState(() => _loading = true);
            _load();
          }
        });
      }
    }
    final c = _ctx;
    final names = [
      'cmFeed',
      'cmAnnouncements',
      'cmPrayerWelfare',
      'cmGroups',
      'cmDirectory',
      'cmGallery',
      'cmCertificates',
      'cmGuidelinesTab',
      if (c?.moderator ?? false) 'cmModeration',
      if (c?.leader ?? false) 'cmInsights',
    ];
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(context.tr('cmCommunity')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        bottom: _tabs == null || c == null
            ? null
            : TabBar(
                controller: _tabs,
                isScrollable: true,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                indicatorColor: Dash.gold,
                tabs: [for (final k in names) Tab(text: context.tr(k))],
              ),
      ),
      body: PageColumn(
        maxWidth: 900,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : c == null
            ? Center(child: Text(context.tr('evNoEvents')))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.tr('cmSubtitle'),
                        style: const TextStyle(color: Dash.mute),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        CmFeedList(
                          key: ValueKey('feed-${c.choirId}'),
                          ctx: c,
                          header: _pinnedStrip(context),
                        ),
                        CmAnnouncementsTab(
                          key: ValueKey('an-${c.choirId}'),
                          ctx: c,
                        ),
                        CmFeedList(
                          key: ValueKey('pr-${c.choirId}'),
                          ctx: c,
                          prayer: true,
                        ),
                        CmGroupsTab(
                          key: ValueKey('gr-${c.choirId}-${c.groups.length}'),
                          ctx: c,
                        ),
                        DirectoryTab(choirId: c.choirId),
                        GalleryTab(choirId: c.choirId),
                        CertificatesTab(choirId: c.choirId),
                        CmGuidelinesTab(
                          key: ValueKey('gd-${c.choirId}'),
                          ctx: c,
                        ),
                        if (c.moderator)
                          CmModerationTab(
                            key: ValueKey('mo-${c.choirId}'),
                            ctx: c,
                          ),
                        if (c.leader)
                          CmInsightsTab(
                            key: ValueKey('in-${c.choirId}'),
                            ctx: c,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget? _pinnedStrip(BuildContext context) {
    if (_pinned.isEmpty) return null;
    return Column(
      children: [
        for (final a in _pinned)
          InkWell(
            onTap: () => _tabs?.animateTo(1),
            child: CmCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(Icons.push_pin, size: 16, color: Dash.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      a.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Dash.navy,
                      ),
                    ),
                  ),
                  Text(
                    context.tr('cmOfficial'),
                    style: const TextStyle(fontSize: 11, color: Dash.mute),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
